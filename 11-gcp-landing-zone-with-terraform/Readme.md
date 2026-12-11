# 11 - GCP Landing Zone with Terraform  🏗️

> Build the foundation every other GCP stack stands on: a bootstrap, folders, a project factory, org policies, central logging and keyless CI.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~75 min | **Cost:** free to read and explore locally. Applying needs a Google Cloud **organization** and billing account; folders, policies and empty projects are free, the log bucket costs cents. Do not apply in a company org without permission.

---

## 🧠 The big idea (real-world analogy)

A landing zone is a **new town plan** you draw before any house is built.

You decide the districts (folders), the rules every building must follow (organization policies), how addresses are named (naming), where the town keeps its CCTV recordings (central logging), and how builders get a pass to enter (identity). Only then do you let people build houses (workloads).

| Town | GCP |
|---|---|
| The whole town | **Organization** |
| Districts (industrial, residential) | **Folders** (`prod`, `nonprod`, `platform`) |
| A plot with a house | **Project** |
| Building code | **Organization policies** |
| Street naming rule | **Naming and labels** |
| CCTV control room | **Central log sink and bucket** |
| Contractor pass that expires | **Workload Identity Federation** |
| The first surveyor's tent | **Bootstrap** (state bucket + deployer identity) |
| Town planning office | **Platform team** |

**Where it breaks:** a town plan is easy to ignore. In GCP, policies are **enforced** by the platform, so a house that breaks the code is simply refused. That is the point.

---

## 🤔 Why does this matter at scale?

- Projects are created by hand in the console, with different names, no labels, the default network, and no owner. Six months later, nobody can say who pays for `test-123`.
- A developer creates a JSON key for a service account and emails it. The org policy that would have blocked that never existed.
- Security asks "show me all admin activity for the last year" and logs sit in 80 projects with 30 days of retention each.
- Terraform state lives on one person's laptop.
- A new team needs a project and waits two weeks for a ticket, because creating one is a manual, risky task.

A landing zone turns all of that into **code, review and a pull request**.

---

## ⚡ In one minute

1. **Bootstrap once** by hand: a seed project, a **state bucket**, a **deployer service account**, and **WIF** for GitHub.
2. **Foundation stack** (CI, remote state): folders, org policies, log sink, a **project factory**.
3. **Project factory** = one `for_each` block that makes many consistent projects from a map.
4. **Org policies** block bad choices (no keys, no public SQL, location limits) for everyone.
5. **Naming and labels** make cost, ownership and automation possible.
6. Reuse proven building blocks: **Cloud Foundation Toolkit** and **Cloud Foundation Fabric**.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Landing zone** | The prepared base environment (hierarchy, policy, logging, identity, network) where workloads land. |
| **Resource hierarchy** | Organization → Folders → Projects → Resources. Policies and IAM flow **down**. |
| **Project factory** | Code that produces projects the same way each time. |
| **Organization policy** | A rule (constraint) that restricts what can be done in a part of the hierarchy. |
| **Constraint** | One named rule, for example `iam.disableServiceAccountKeyCreation`. |
| **Seed project** | The project that holds Terraform's own state and identity. |
| **Bootstrap** | The one-time step that creates what Terraform needs in order to run. |
| **WIF** | Workload Identity Federation: trade an outside identity for a short-lived Google token. |
| **Log sink** | A rule that copies matching logs to a destination. |
| **CFT / Fabric** | Google's two open-source Terraform module collections. |

---

## 🛠️ Before you start

**Assumed you can already:** write `for_each` over maps of objects (module 06), design modules (05), use remote state and a GCS backend (03), authenticate and impersonate (08), and understand IAM basics.

**To read and explore (free):** only Terraform 1.9+. We will use `terraform console`, `validate` and `fmt`, which need no credentials.

**To actually apply:** a Google Cloud organization, a billing account, and an admin who agrees. Use a throwaway test org if you can. Values always come from variables (`org_id`, `billing_account_id`); nothing is hardcoded. Region is `us-central1`.

**Folder map:**

```text
11-gcp-landing-zone-with-terraform/
  bootstrap/main.tf      <- run once, by a human, local state
  versions.tf variables.tf locals.tf
  folders.tf projects.tf org_policies.tf logging.tf outputs.tf   <- foundation stack
```

---

## 1. The resource hierarchy and why it drives everything

```mermaid
graph TD
  O[Organization] --> F1[Folder: platform]
  O --> F2[Folder: nonprod]
  O --> F3[Folder: prod]
  F1 --> P1[Project: logging]
  F2 --> P2[Project: web-dev]
  F3 --> P3[Project: web-prod]
```

Three rules to remember:

1. **IAM and org policies inherit downward.** A role at a folder applies to every project inside.
2. **Billing is attached per project.** The folder structure is for governance, not cost; labels and billing export do cost.
3. A project is the unit of **quota, API enablement, and blast radius**.

### 1.1 Designing folders

Keep it shallow. Two or three levels are plenty. Common shapes:

| Shape | Folders | Good for |
|---|---|---|
| By environment | `prod`, `nonprod`, `platform` | Most companies. Policy differs by environment |
| By team then env | `team-a/prod`, `team-a/dev` | Large orgs with strong team autonomy |
| By business unit | `retail`, `banking` | Regulated, separated units |

Avoid deep trees: every level multiplies the places where IAM and policy can be set, and moving projects later is disruptive.

---

## 2. Bootstrap: the chicken-and-egg step

Terraform needs a **state bucket** and an **identity** before it can run in CI. But those things are themselves infrastructure. The answer is a tiny stack applied **once** by a human with **local state**:

```hcl
resource "google_storage_bucket" "state" {
  name                        = "${var.project_id}-tfstate"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  lifecycle {
    prevent_destroy = true
  }
}
```

Line by line:

- Bucket names are global, so the project id is a convenient unique prefix.
- `uniform_bucket_level_access` means IAM only, no per-object ACLs.
- `public_access_prevention = "enforced"` makes it impossible to expose by mistake.
- `versioning` lets you restore a previous state (module 02 and 21 use this).
- `prevent_destroy` is the seatbelt from module 07. Real protection is also IAM and, optionally, a retention policy.

Then the identity and its permissions:

```hcl
resource "google_service_account" "deployer" {
  project    = var.project_id
  account_id = "tf-deployer"
}

resource "google_organization_iam_member" "deployer" {
  for_each = toset([
    "roles/resourcemanager.folderAdmin",
    "roles/resourcemanager.projectCreator",
    "roles/orgpolicy.policyAdmin",
    "roles/logging.configWriter",
  ])
  org_id = var.org_id
  role   = each.key
  member = "serviceAccount:${google_service_account.deployer.email}"
}
```

This identity is **very powerful**. Protect it: nobody uses it by hand, only CI via WIF.

### 2.1 Keyless CI with WIF

```hcl
resource "google_iam_workload_identity_pool_provider" "github" {
  # ...
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
  }
  attribute_condition = "assertion.repository == \"${var.github_repository}\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}
```

How it works, in plain steps:

1. GitHub Actions gives the job a signed token ("I am repo X, branch Y").
2. The job sends it to Google's Security Token Service.
3. Google checks the signature and your **attribute condition**.
4. If OK, the job may impersonate the deployer service account for about an hour.

**Why `attribute_condition` matters:** without it, *any* GitHub repository in the world could present a valid token to your pool. Always restrict to your repository (and ideally to a branch or environment). A provider without a condition is a common real-world security finding.

### 2.2 After bootstrap: move to remote state

The bootstrap stack itself keeps its local state at first. Many teams then add a `backend "gcs"` block pointing at the bucket it just created and run `terraform init -migrate-state` (module 03). Either is fine, but write down where the bootstrap state lives and who can read it, because it is the key to the kingdom.

---

## 3. The foundation stack

All files below are in the folder root, and they run **after** bootstrap, in CI, using the deployer identity.

### 3.1 Naming and labels as code

```hcl
locals {
  project_ids = {
    for name, p in var.projects : name => "${var.org_prefix}-${name}"
  }

  base_labels = {
    managed-by = "terraform"
    org        = var.org_prefix
  }

  project_labels = {
    for name, p in var.projects : name => merge(
      local.base_labels,
      { env = p.env, workload = name },
      p.labels,
    )
  }
}
```

Why a convention in code?

- Project ids are **global, permanent and limited to 30 characters**. Mistakes cannot be fixed by renaming. After deletion an id is reserved for about 30 days.
- Labels drive **cost reports** (billing export grouped by `env` or `workload`) and automation. Missing labels = unattributable spend.
- `merge` lets a project add labels but never remove the base ones, because the base is applied first and project labels on top (they could override, so review them).

The convention in this folder: `<prefix>-<workload>` for ids, and labels `managed-by`, `org`, `env`, `workload`. Some teams also include the environment and a short random suffix in ids so names are not guessable or clashing. Pick one and write it down.

### 3.2 Folders from a map

```hcl
resource "google_folder" "top" {
  for_each     = local.top_folders
  display_name = each.key
  parent       = local.org_parent
}

resource "google_folder" "child" {
  for_each     = local.child_folders
  display_name = each.key
  parent       = google_folder.top[each.value].name
}
```

Two blocks (top and child) keep the example simple and avoid a self-reference. More than two levels is usually a smell. Note that `parent` of a folder uses the folder's `name` (format `folders/123`), whereas `folder_id` on a project is the bare number.

> Moving a folder or project to a different parent is an **in-place** change in GCP, not a replace, but it changes inherited IAM and policies at once. Review that plan carefully.

### 3.3 The project factory

```hcl
resource "google_project" "this" {
  for_each = var.projects

  project_id      = local.project_ids[each.key]
  name            = local.project_ids[each.key]
  folder_id       = local.folder_ids[each.value.folder]
  billing_account = var.billing_account_id
  labels          = local.project_labels[each.key]

  auto_create_network = false
  deletion_policy     = "PREVENT"

  lifecycle {
    precondition {
      condition     = length(local.project_ids[each.key]) <= 30
      error_message = "Project id '${local.project_ids[each.key]}' is longer than 30 characters."
    }
  }
}
```

Points to notice:

- **One block, many projects.** Adding a project is a three-line change to a map. That is the whole value.
- `auto_create_network = false`: new projects start with no default VPC (which has permissive firewall rules). Networks come from module 12.
- `deletion_policy = "PREVENT"` stops `terraform destroy` from deleting a project. The default in recent provider versions is already protective, but writing it explains your intention. Check the provider docs for the accepted values of your pinned version.
- The `precondition` turns a late API error into an early, clear one (module 07).
- Keys of the map (`web-prod`) are **forever**. If you rename a key, Terraform plans to destroy and create. Changing keys without `moved` blocks is the number one landing-zone mistake (module 06 and 20).

#### APIs, with a stable key

```hcl
project_apis = merge([
  for name, p in var.projects : {
    for api in p.apis : "${name}/${api}" => { project = name, api = api }
  }
]...)

resource "google_project_service" "this" {
  for_each = local.project_apis
  project  = google_project.this[each.value.project].project_id
  service  = each.value.api

  disable_on_destroy = false
}
```

The key is `"web-prod/compute.googleapis.com"`. Adding or removing one API never shifts the others, which is what a list index (`count`) would do. `disable_on_destroy = false` avoids turning a service off (and breaking things that use it) when the resource is dropped from code.

Try it now (free, no credentials):

```bash
terraform init -backend=false
echo 'keys(local.project_apis)' | terraform console -var org_id=1 -var billing_account_id=000000-000000-000000
```

### 3.4 Organization policies

```hcl
locals {
  enforced_constraints = toset([
    "iam.disableServiceAccountKeyCreation",
    "compute.requireOsLogin",
    "storage.uniformBucketLevelAccess",
    "compute.skipDefaultNetworkCreation",
    "sql.restrictPublicIp",
  ])
}

resource "google_org_policy_policy" "enforced" {
  for_each = local.enforced_constraints

  name   = "${local.org_parent}/policies/${each.key}"
  parent = local.org_parent

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}
```

Notes:

- Use the newer `google_org_policy_policy` (v2 API). Older `google_organization_policy` is the legacy form.
- `enforce` takes the **string** `"TRUE"` or `"FALSE"`.
- A **list** constraint like `gcp.resourceLocations` uses `values { allowed_values = [...] }` and accepts **value groups** such as `in:us-locations`.
- Policies can be set at org, folder or project. A lower level can override unless the parent forbids it. Start at the org and add folder-level exceptions as code with a comment.
- Each constraint name must be exactly right. Check the current list in the org policy constraints docs; names do change over time and some have been renamed.

**Roll out gradually.** Enforcing `compute.requireOsLogin` on a running org may break existing workflows. Use the Policy Simulator or **dry-run** mode where available, announce, then enforce.

### 3.5 Central logging

```hcl
resource "google_logging_project_bucket_config" "audit" {
  project        = google_project.this["logging"].project_id
  location       = "global"
  bucket_id      = "org-audit"
  retention_days = 400
}

resource "google_logging_organization_sink" "audit" {
  name             = "org-audit-to-central"
  org_id           = var.org_id
  include_children = true
  destination      = "logging.googleapis.com/${google_logging_project_bucket_config.audit.id}"
  filter           = "logName:\"cloudaudit.googleapis.com\""
}

resource "google_project_iam_member" "sink_writer" {
  project = google_project.this["logging"].project_id
  role    = "roles/logging.bucketWriter"
  member  = google_logging_organization_sink.audit.writer_identity
}
```

How it fits together:

1. Every project writes audit logs.
2. The **organization sink** (with `include_children = true`) copies matching logs from all projects.
3. The sink writes as its own **writer identity**, which you must grant permission on the destination (the last block).
4. One central log bucket holds them for 400 days and can be locked or exported to BigQuery or Cloud Storage for long-term retention.

Without the IAM member, the sink exists but silently delivers nothing. This is a classic "it applied, but logs are missing" failure.

### 3.6 Budgets and billing

Billing alerts belong in the landing zone too (a budget per project or folder with email or Pub/Sub alerts). They need an extra API and a billing role, so module 17 covers them with the cost guardrails.

---

## 4. Do not write everything from scratch

Google publishes two open-source Terraform module collections:

| Collection | What it is | Style |
|---|---|---|
| **Cloud Foundation Toolkit (CFT)** (`terraform-google-modules` on GitHub, with modules in the registry such as `terraform-google-modules/project-factory/google`) | Many focused modules: project factory, network, IAM, log export, bootstrap | Variable-driven modules, one per task |
| **Cloud Foundation Fabric** (`GoogleCloudPlatform/cloud-foundation-fabric`) | Modules and complete blueprints (including a full FAST landing zone) | Opinionated, very flexible, a "factory" approach driven by YAML files |

When to use which:

| Situation | Choose |
|---|---|
| Learning, small org, want to understand every line | Write your own like this folder |
| Need a proven project factory quickly | CFT project-factory module |
| Large org wanting an opinionated end-to-end blueprint | Fabric FAST |
| Strong platform team that wants to own the design | Own thin modules, borrowing ideas from both |

Always **pin a version**, read the module's source before trusting it with org-level permissions, and test upgrades in a sandbox org. Check each project's docs for current module names and inputs.

---

## 5. Day-two: how this stack is used

- A team asks for a project. They open a PR that adds one entry to the `projects` map.
- CI shows the plan: one project, its APIs, nothing else. A platform reviewer approves.
- On merge, CI applies as the deployer via WIF.
- The new project's output (`projects`) is read by downstream stacks (network, app) as a contract.

```mermaid
graph LR
  Dev[PR: add map entry] --> CI[CI plan]
  CI --> Rev[Platform review]
  Rev --> Apply[Apply as deployer SA via WIF]
  Apply --> Out[outputs: project ids]
  Out --> Next[Network and app stacks]
```

---

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| Hand-written foundation (this folder) | Fully understood, small | You own every upgrade and edge case | Small to mid orgs, learning |
| CFT modules | Proven, maintained | Many modules, versions to track | Common needs, fast start |
| Fabric / FAST | Complete, opinionated | Steeper learning curve | Large orgs, greenfield |
| Click-ops | Fast first day | No review, no repeatability | Never for production |
| One state for everything | Simple | Huge blast radius, slow plans | Tiny labs only |
| Separate stacks (bootstrap, foundation, network, per-app) | Small blast radius, parallel teams | More plumbing | Production |
| Factory fed by YAML/maps | Teams add projects without HCL skill | Needs validation | Many projects |

### Failure modes and blast radius

- **Org policy too strict** breaks running workloads. Mitigate: dry-run, folder-by-folder rollout, a break-glass exception process.
- **Wrong folder move** changes inherited IAM instantly.
- **Renamed map key** → destroy and recreate a project (blocked by `deletion_policy = "PREVENT"`, which turns a disaster into an error).
- **Deployer SA compromised** = org-wide control. Mitigate: WIF with repo/branch conditions, no keys, audit logs, alerts on its use, approval gates in CI, plan-only identity for PRs.
- **Lost bootstrap state** → recovery by import (module 02, 21). Keep the bucket versioned and its path documented.
- **API enablement races.** A resource may fail because its API is not on yet. Reference `google_project_service` via `depends_on` or by attribute.

### Limits and quotas

- Projects per billing account have default quotas; request increases early.
- Project ids: 6 to 30 characters, globally unique, not reusable for about 30 days after deletion.
- Folder depth: GCP supports a maximum of 10 levels; recommended is far fewer.
- Org-level API calls (org policy, folders) are rate limited; large applies may see 429s (module 21).
- `google_project_service` calls are slow; batching and `parallelism` help.

### Security

- Separate **plan** and **apply** identities. PR plans run read-only.
- Keep the deployer's roles narrow. Prefer folder-level roles over org-level where the design allows.
- Org policies: no SA keys, no external IPs by default, location restriction, uniform bucket access, shielded VMs.
- Protect the log bucket: retention lock for compliance, restrict who can delete or change sinks.
- Restrict who can edit the foundation repo (CODEOWNERS, protected branch).

### Cost

The landing zone itself is nearly free. Costs come from: the log bucket (ingestion and storage per GB), KMS if used, and the *discipline of labels* that makes the rest of the bill understandable. Set budgets from day one.

### Anti-patterns

- Everything in one folder-less org with default network and owner roles.
- Editing the project factory output by hand in the console.
- Using the project **name** or a mutable attribute as a map key.
- A deployer SA with `Owner` on the org.
- Org policies applied directly in the console "just this once".
- No `attribute_condition` on WIF.

### What big teams do

A dedicated **platform team** owns this stack. Product teams request projects through a PR or a YAML form. Everything else (networks, clusters, apps) lives in **later layers** that consume this layer's outputs (module 22). Changes to org policy and IAM need senior review. Quarterly access reviews and drift detection (module 18) keep the foundation honest.

---

## 🧪 Hands-on

Two parts. **Part A is free and needs no credentials.** Part B applies to a real organization, so only do it with permission.

### Part A: explore and validate

```bash
cd 11-gcp-landing-zone-with-terraform
terraform init -backend=false
terraform validate
terraform fmt -check -recursive
```

✅ `Success! The configuration is valid.`

Explore the logic:

```bash
terraform console -var org_id=123456789 -var billing_account_id=000000-000000-000000
```

Inside the console try:

```text
local.project_ids
keys(local.project_apis)
local.project_labels["web-prod"]
local.top_folders
```

✅ You see the `acme-...` ids, the stable `project/api` keys and the merged labels.

Now break a rule on purpose: add a project called `a-very-long-workload-name-for-testing` to the default `projects` variable value and run `terraform console` again with `local.project_ids`. The id will exceed 30 characters. A real plan would stop with your `precondition` message. (Revert the change after.)

Validate the bootstrap too:

```bash
cd bootstrap
terraform init -backend=false
terraform validate
cd ..
```

### Part B: apply for real (optional, careful)

Cost: folders, policies and empty projects are free; the log bucket costs cents. Region `us-central1`. Needs: org, billing account, seed project, Org Admin rights.

1. Create a seed project by hand (once), for example in a sandbox folder.
2. Bootstrap:

```bash
cd bootstrap
gcloud auth application-default login
terraform init
terraform apply \
  -var project_id=SEED_PROJECT_ID \
  -var org_id=ORG_ID \
  -var billing_account_id=BILLING_ID \
  -var github_repository=OWNER/REPO
```

✅ Outputs: the state bucket, the deployer email, and the WIF provider name.

3. In the foundation stack, enable the `backend "gcs"` block in `versions.tf` with the bucket name, then:

```bash
cd ..
terraform init
terraform plan \
  -var org_id=ORG_ID \
  -var billing_account_id=BILLING_ID \
  -var deployer_sa_email=tf-deployer@SEED_PROJECT_ID.iam.gserviceaccount.com
```

✅ A plan with 3 folders, 3 projects, a handful of API enablements, 6 org policies, a log bucket and a sink. Read it fully before any apply.

**What just happened?** The plan ran as the deployer service account (impersonation), stored state in the versioned bucket, and described the whole foundation as code.

---

## 🧹 Clean up

Part A: `rm -rf .terraform .terraform.lock.hcl bootstrap/.terraform bootstrap/.terraform.lock.hcl`.

Part B: this stack is protected on purpose. To remove a test foundation:

1. Set `deletion_policy = "DELETE"` on the projects and apply that change.
2. Destroy the foundation stack with the same `-var` values you used to plan.
3. In `bootstrap/`, remove `prevent_destroy` from the bucket (and empty it), then destroy it.
4. Delete the seed project by hand.

Projects are scheduled for deletion and stay recoverable for about 30 days. Org policies are removed with the destroy.

---

## ⚠️ Common mistakes

| Mistake | Fix |
|---|---|
| Putting the state bucket in the stack it stores state for | Use a separate bootstrap stack |
| Renaming project map keys | Use `moved` blocks or never rename keys |
| WIF provider without `attribute_condition` | Always restrict repository and, ideally, branch |
| Sink created but no IAM for its writer identity | Grant `roles/logging.bucketWriter` on the destination |
| Enforcing org policies everywhere on day one | Dry-run, then roll out per folder |
| Keeping the default network | `auto_create_network = false` and the skip-default-network policy |
| Listing APIs with `count` | `for_each` with stable keys |
| Over-powered deployer (Owner on org) | Narrow, specific roles |
| Hardcoded org and billing ids | Variables |

---

## ✅ Check yourself

**1. Why does bootstrap exist as a separate stack?**
<details><summary>Answer</summary>
Terraform needs a state bucket and an identity before it can run in CI, and those cannot be created by the stack that needs them. It is applied once by a human with local state.
</details>

**2. Why key `google_project_service` by `"project/api"` instead of using a list?**
<details><summary>Answer</summary>
Stable keys mean adding or removing one API does not shift the others. List indexes (`count`) cause unnecessary destroy and create.
</details>

**3. What does `attribute_condition` on a WIF provider protect against?**
<details><summary>Answer</summary>
Without it, any GitHub repository could present a valid token to the pool. The condition limits it to your repository (or branch).
</details>

**4. Your org sink exists but the bucket is empty. Likely cause?**
<details><summary>Answer</summary>
The sink's `writer_identity` has no `roles/logging.bucketWriter` on the destination, or the filter matches nothing.
</details>

**5. (Architect) Folder structure: by environment or by team?**
<details><summary>Answer</summary>
Environment-first (`prod`, `nonprod`, `platform`) works for most because policy and access differ by environment. Add team folders underneath for large orgs. Keep depth small, because moving projects later changes inherited IAM and policy.
</details>

**6. (Architect) The deployer service account is the most powerful identity you own. How do you reduce the risk?**
<details><summary>Answer</summary>
No keys, WIF with repo and branch conditions, apply only from protected branch behind approval, separate read-only plan identity, narrower roles at folder level, split foundation into layers with separate identities, audit-log alerts on its use, and tested break-glass access.
</details>

---

## 🎤 Interview questions

<details><summary>1. What is a landing zone?</summary>
A prepared cloud base: resource hierarchy, org policies, identity, logging, networking and a way to create projects, so workloads start compliant.
</details>

<details><summary>2. What is a project factory and why use one?</summary>
Code that creates projects consistently from a small input (map or YAML): names, labels, billing, APIs, folder. It removes tickets and drift between projects.
</details>

<details><summary>3. How do you handle the Terraform state bucket chicken-and-egg problem?</summary>
A small bootstrap stack applied once with local state creates the bucket and deployer identity. Later stacks use the remote backend. Optionally migrate the bootstrap state into the bucket.
</details>

<details><summary>4. Why use org policies if you already have IAM?</summary>
IAM says who can do things. Org policies say what is allowed at all, regardless of who, for example "no service account keys". They are guard rails.
</details>

<details><summary>5. How do you give GitHub Actions access without keys?</summary>
Workload Identity Federation: a pool and OIDC provider with an attribute condition on the repository, and `roles/iam.workloadIdentityUser` for that principal on the deployer service account.
</details>

<details><summary>6. CFT vs Fabric?</summary>
CFT is a set of focused, variable-driven modules. Fabric offers flexible modules plus complete opinionated blueprints (FAST). Pin versions and read sources for either.
</details>

---

## 📚 Official docs

- [Google Cloud: enterprise foundations blueprint](https://cloud.google.com/architecture/security-foundations)
- [Resource hierarchy](https://cloud.google.com/resource-manager/docs/cloud-platform-resource-hierarchy)
- [Organization policy constraints](https://cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints)
- [Workload Identity Federation](https://cloud.google.com/iam/docs/workload-identity-federation)
- [google_project resource](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/google_project)
- [google_org_policy_policy](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/org_policy_policy)
- [Cloud Foundation Toolkit](https://cloud.google.com/docs/terraform/blueprints/terraform-blueprints)
- [Cloud Foundation Fabric](https://github.com/GoogleCloudPlatform/cloud-foundation-fabric)

---

**Previous:** [10 - Provisioners and integrating other tools](../10-provisioners-and-integrating-other-tools/Readme.md)  |  **Next:** [12 - GCP networking at scale](../12-gcp-networking-at-scale/Readme.md)
