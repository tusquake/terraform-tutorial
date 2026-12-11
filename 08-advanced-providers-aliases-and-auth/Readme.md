# 08 - Advanced Providers, Aliases and Auth  🏗️

> Run one config against many regions, projects and identities, pass providers into modules the right way, and authenticate without long-lived keys.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free for the local hands-on; the optional `gcp-example/` creates two empty buckets (pennies, destroy at the end)

---

## 🧠 The big idea (real-world analogy)

A provider is like a **translator you hire** to talk to a foreign office (GCP, AWS, Kubernetes).

A **provider configuration** is the translator's *briefing*: which country (region), which company you act for (project), and whose **badge** they show at the door (credentials).

Now imagine one meeting that needs to talk to **two offices**: Iowa and Virginia. You hire the same kind of translator twice, with two different briefings. You give each a nickname: "default" and "dr". That nickname is an **alias**.

| Office visit | Terraform |
|---|---|
| The translator's skills | The **provider plugin** (a binary) |
| The briefing | A **provider block** (configuration) |
| A nickname for a second briefing | An **alias** |
| Who signs the visitor badge | **Credentials** (ADC, impersonation, WIF) |
| Handing a translator to a subcontractor | **Passing providers to a module** |
| "Skills" version number | **Version constraint** and **lock file** |

**Where it breaks:** a real translator can be re-briefed mid-meeting. A provider configuration is fixed for the whole run, and it cannot depend on a value that is only known after apply (for example "the region of a cluster I am about to create"). That limit causes many real design problems.

---

## 🤔 Why does this matter at scale?

- A team deploys to 3 regions by **copy-pasting** the whole config three times. Fixes land in two copies and not the third.
- A module has its own `provider "google"` block. Now it **cannot be removed** without leaving orphaned resources (Terraform needs the provider to destroy them).
- Engineers keep **JSON key files** for a service account in their home folders. One leaks, and an auditor asks for a 90-day rotation plan across 40 people.
- A provider auto-upgrades overnight (`>= 5.0`), a default changes, and Monday's plan shows 200 diffs nobody caused.
- A cluster and the Kubernetes provider are created in the **same** apply. The provider needs the cluster endpoint, which does not exist yet.

---

## ⚡ In one minute

- **Alias** = more than one configuration of the same provider. Pick it per resource with `provider = google.dr`.
- **Modules** get the default provider automatically. Extra ones are passed with `providers = { ... }` and declared with `configuration_aliases`.
- **Never put `provider` blocks inside reusable modules.**
- **Auth:** use short-lived credentials. Impersonate a service account or use Workload Identity Federation in CI. Avoid JSON keys.
- **Versions:** constrain with `~>` in code, **commit the lock file**, and consider a mirror for locked-down networks.
- **Provider-defined functions** (1.8+): `provider::name::function(...)`.
- **`google` vs `google-beta`:** same resources, but beta exposes preview features. Mixing them needs care.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Provider configuration** | One set of settings for a provider (a `provider` block). |
| **Alias** | A nickname for a non-default configuration. |
| **Default configuration** | The provider block with no alias. Resources use it unless told otherwise. |
| **`configuration_aliases`** | A module's way of saying "the caller must give me these extra providers". |
| **Proxy configuration** | A provider reference passed down in the `providers` map. |
| **ADC** | Application Default Credentials. Google's "find my credentials automatically" chain. |
| **Impersonation** | Acting as a service account using a short-lived token, without holding its key. |
| **WIF** | Workload Identity Federation. Trade an outside identity (GitHub, for example) for a Google token. |
| **Lock file** | `.terraform.lock.hcl`. Records exact provider versions and checksums. |
| **Provider-defined function** | A function that ships inside a provider, called as `provider::<name>::<func>`. |

---

## 🛠️ Before you start

**Assumed you can already:** declare `required_providers`, write a basic `provider` block, use data sources, call a module, and run `init` / `plan` / `apply`.

**Local hands-on** uses the `local` provider and Terraform's built-in `terraform` provider: free, no account.

**Optional GCP part** (`gcp-example/`): needs a **sandbox** project, `gcloud auth application-default login`, and costs almost nothing. It always uses a variable `project_id` and region `us-central1`.

Folder map:

```text
08-advanced-providers-aliases-and-auth/
  versions.tf  main.tf  outputs.tf
  modules/writer/main.tf        <- a module that wants two providers
  gcp-example/                  <- real GCP: regions, impersonation, beta, functions
```

---

## 1. Provider basics, one level deeper

### 1.1 Three different things people mix up

| Thing | Where | What it does |
|---|---|---|
| `required_providers` | `terraform {}` block | Says **which plugin** (source and version range). Needed in every module that uses it. |
| `provider "x" {}` | Root module | **Configures** the plugin (region, project, creds). |
| `provider = x.alias` | On a resource | Chooses **which configuration** a resource uses. |

If you do not write a provider block, Terraform uses an **empty default configuration**. That is fine for `random` and `local`, and for `google` when all settings come from environment variables.

### 1.2 Provider configuration is evaluated early

Terraform has to configure a provider **before** it can plan resources that use it. So a provider block can use variables, locals and data sources that are known at plan time, but it **cannot** safely use attributes of resources that will be created in the same run.

```hcl
# DANGEROUS: endpoint does not exist until the cluster is created
provider "kubernetes" {
  host = "https://${google_container_cluster.main.endpoint}"
}
```

This sometimes works on a re-run and fails on the first run. The cure is architectural: **split the cluster and its workloads into separate stacks** (module 15 explains this).

---

## 2. Aliases: several configurations of one provider

```hcl
provider "local" {}                # default

provider "local" {
  alias = "secondary"              # a named second configuration
}

resource "local_file" "primary" {
  filename = "${path.module}/out/primary.txt"
  content  = "made by the default provider\n"
}

resource "local_file" "secondary" {
  provider = local.secondary       # <type>.<alias>
  filename = "${path.module}/out/secondary.txt"
  content  = "made by local.secondary\n"
}
```

Line by line:

- The first block is the default. Every resource of type `local_*` uses it unless told otherwise.
- The second block has `alias`, so it never gets used by accident.
- `provider = local.secondary` is a reference **without quotes**, in the form `<provider name>.<alias>`.

### 2.1 The real-world version: two regions

```hcl
provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google" {
  alias   = "dr"
  project = var.project_id
  region  = var.dr_region
}

resource "google_storage_bucket" "dr" {
  provider = google.dr
  name     = "${var.project_id}-demo-dr"
  location = var.dr_region
  # ...
}
```

### 2.2 A limitation you must know

**You cannot use `for_each` or `count` on a provider block** in Terraform. So "one provider per region in a list" needs one hand-written alias per region. Common workarounds:

| Approach | Notes |
|---|---|
| Write the aliases by hand (or generate them with a script) | Clear, but boring and repetitive |
| One stack per region, same module, different variable values | Best isolation. The standard answer at scale |
| OpenTofu 1.9+ | Supports `for_each` on providers (a real difference between the two tools) |

Also: `provider` references are static. You cannot write `provider = google[var.which]`. This is why "region as a variable that picks a provider" does not work.

---

## 3. Passing providers to modules

### 3.1 The default flows down by itself

If a module uses `google_storage_bucket` and you have a default `google` configuration, the module just uses it. You write nothing.

### 3.2 Extra providers must be passed explicitly

In the **child module**, declare what it expects:

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
      configuration_aliases = [local.alt]
    }
  }
}

resource "local_file" "alt" {
  provider = local.alt
  # ...
}
```

In the **caller**:

```hcl
module "writer_other" {
  source = "./modules/writer"
  name   = "two"

  providers = {
    local     = local              # inside the module "local" = our default
    local.alt = local.secondary    # inside the module "local.alt" = our alias
  }
}
```

Read the map as **"name the module uses = configuration I own"**.

```mermaid
graph LR
  R1[root: provider local] --> M1[module: local]
  R2[root: provider local.secondary] --> M2[module: local.alt]
```

### 3.3 Why a module must not contain `provider` blocks

| Problem | Why |
|---|---|
| Cannot be removed cleanly | If you delete a module call, its resources must be destroyed. Terraform needs the module's provider to do it, but that block disappeared with the module. You get an error. |
| Cannot use `count` / `for_each` on the module | Modules with their own provider blocks are not allowed to use them. |
| Hidden settings | A reader of the root cannot tell which account or region the module touches. |

**Rule:** reusable modules declare `required_providers` (and `configuration_aliases` if they need more than one). Only the **root module** configures providers.

### 3.4 Multi-project or multi-region with `for_each` on modules

You cannot loop a provider, but you can loop a module call only if the provider is the same. For different regions, write one module call per alias:

```hcl
module "app_us" {
  source    = "./modules/app"
  providers = { google = google }
}

module "app_dr" {
  source    = "./modules/app"
  providers = { google = google.dr }
}
```

---

## 4. Authentication: from keys to short-lived identity

### 4.1 The ladder of safety (worst to best)

| Rung | How | Verdict |
|---|---|---|
| 1 | JSON key file in the repo | Never. Leaks, never expires |
| 2 | JSON key in `GOOGLE_CREDENTIALS` on a laptop | Long-lived. Rotation burden |
| 3 | Your own user ADC (`gcloud auth application-default login`) | Fine for **learning and read-only sandbox work** |
| 4 | **Service account impersonation** | Good. Your identity gets a short-lived token for the SA |
| 5 | **Workload Identity Federation** (CI) | Best for pipelines. No secret exists at all |

### 4.2 How ADC finds credentials

The google provider looks in this order (check the docs for the exact current order):

1. `credentials` argument or `GOOGLE_CREDENTIALS` environment variable
2. `access_token` / `GOOGLE_OAUTH_ACCESS_TOKEN`
3. Application Default Credentials: `GOOGLE_APPLICATION_CREDENTIALS`, then `gcloud` ADC file, then the metadata server (on GCE, Cloud Run, GKE)

In a CI job on GitHub Actions the Google auth action puts short-lived credentials into the environment, so the provider block can stay empty of credentials.

### 4.3 Impersonation

```hcl
provider "google" {
  project                     = var.project_id
  region                      = var.region
  impersonate_service_account = "tf-deployer@my-project.iam.gserviceaccount.com"
}
```

What happens: your identity (user or CI) calls the IAM Credentials API to mint a short-lived token **for** the service account. You need the role `roles/iam.serviceAccountTokenCreator` on that service account. Benefits:

- No key to steal.
- Every action in audit logs shows the service account **and** who impersonated it.
- One SA per environment gives you a clean blast-radius boundary (prod SA cannot touch dev).

In the folder example the value comes from `var.deployer_sa_email` and is `null` when empty, meaning "do not impersonate". A `null` argument is the same as leaving it out.

There is also `impersonate_service_account_delegates` for chains (A impersonates B impersonates C). Use it only when you have a real reason.

### 4.4 A different identity for a different job

Different resources sometimes need different identities, for example one SA for networking and another for the app project. Create aliases, each with its own `impersonate_service_account`. You will see this in the landing zone (module 11).

### 4.5 Quota and billing project

Some Google APIs bill quota to the project of the **credentials**, not the project you are changing. Two provider settings control this (check the docs for their current behaviour): `user_project_override` and `billing_project`. If you see `403 ... API has not been used in project 123456` where the number is not your project, this is the likely cause.

### 4.6 Provider settings you meet at scale

| Setting | Why |
|---|---|
| `request_timeout` | Slow APIs |
| `batching` block | Groups many calls (such as enabling APIs) to avoid quota errors |
| `default_labels` | Labels applied to every resource that supports them. Good for governance |
| `add_terraform_attribution_label` | Controls an automatic attribution label. Know that it exists, so a surprise label diff is not a mystery |

All of these are real google provider arguments in 6.x, but argument lists change, so check the docs page for your pinned version before relying on them.

---

## 5. `google` vs `google-beta`

Two plugins built from one codebase. `google-beta` additionally exposes **preview** features and arguments.

```hcl
resource "google_compute_instance" "web" {
  provider = google-beta
  # uses an argument that only exists in beta
}
```

Rules that keep you safe:

1. Use plain `google` by default. Reach for beta only when the docs mark the argument as beta.
2. **Pin both providers to the same version range.** They are released together.
3. If one resource uses beta and a **related** resource uses GA, behaviour is usually fine, but a resource should not flip between the two over time (that causes surprise diffs).
4. Preview features may change. Never build core production paths on them without a plan to migrate.

---

## 6. Provider-defined functions

Since Terraform 1.8, providers can ship their own functions. The call syntax:

```hcl
provider::<provider name>::<function>(args)
```

The module must declare the provider in `required_providers`. Our local example uses the built-in `terraform` provider (free, no download):

```hcl
terraform {
  required_providers {
    terraform = {
      source = "terraform.io/builtin/terraform"
    }
  }
}

locals {
  as_hcl  = provider::terraform::encode_expr({ region = "us-central1", zones = ["a", "b"] })
  decoded = provider::terraform::decode_tfvars("project = \"demo\"\ncount = 3")
}
```

The google provider ships helpers for parsing ids, such as `provider::google::name_from_id(...)`, which returns the short name from a full id or self link. Other ones parse project, region and zone parts from an id (check the provider docs for the exact list and names).

Why it matters: before, people used `split("/", self_link)[5]`, which breaks silently when the format changes. A provider function is tested and versioned with the provider.

---

## 7. Versions, lock files, and mirrors

### 7.1 Three layers of control

| Layer | Where | What it does |
|---|---|---|
| Constraint | `version = "~> 6.0"` | Allowed range: `>= 6.0, < 7.0` |
| Lock file | `.terraform.lock.hcl` | The **exact** version and checksums chosen |
| Mirror | CLI config | Where plugins are downloaded from |

### 7.2 Constraint cheat-sheet

| Written | Means |
|---|---|
| `~> 6.0` | `>= 6.0` and `< 7.0` (minor updates allowed) |
| `~> 6.12.0` | `>= 6.12.0` and `< 6.13.0` (patch updates only) |
| `>= 6.0` | No upper bound. Dangerous. |
| `= 6.12.0` | Exactly this. Safe but needs manual bumps |

### 7.3 The lock file

- **Commit it** for root modules. It is what makes `init` on your laptop and in CI pick the same version.
- Upgrade on purpose: `terraform init -upgrade`, review the diff to the lock file in a PR.
- Do **not** commit a lock file inside reusable modules.
- Multi-platform teams: record checksums for every platform CI and laptops use:

```bash
terraform providers lock -platform=linux_amd64 -platform=darwin_arm64
```

Otherwise a Mac user can commit a lock that only has Mac checksums, and CI on Linux fails the checksum check.

### 7.4 Mirrors for restricted networks

If CI cannot reach `registry.terraform.io`, you can use a CLI configuration (`~/.terraformrc` or `TF_CLI_CONFIG_FILE`) with `provider_installation { filesystem_mirror {...} }` or `network_mirror {...}`. You copy the provider packages once into an internal location with `terraform providers mirror <dir>`. This also protects you if the public registry has an outage. Look up the exact syntax in the CLI configuration docs.

---

## 8. Data sources for cross-stack lookups

When stack B needs something from stack A, there are three common ways:

| Method | Looks like | Notes |
|---|---|---|
| `terraform_remote_state` | Reads A's outputs from A's state | Couples B to A's **state access** and output names (module 03) |
| **Data source** against the cloud | `data "google_compute_network" "main" { name = "x" }` | Reads the **real object**. Needs only read IAM on the cloud, not on state |
| Published contract (Secret Manager, SSM, a config bucket) | Read a value A deliberately published | Most decoupled |

Data sources are usually the cleanest cross-stack link because they ask the cloud, and they break with a clear "not found" message if the other stack is not there. Combine with a `precondition` to give a friendly error:

```hcl
data "google_compute_network" "shared" {
  name    = var.network_name
  project = var.host_project_id
}
```

A data source is read at plan time when its arguments are known. If an argument is not known until apply, the read is deferred, and everything that uses it becomes "known after apply".

---

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| Aliases in one stack (multi-region) | One plan, one state, easy dependencies | Big blast radius, one failure blocks all regions, aliases cannot loop | 2-3 tightly coupled regions |
| One stack per region/env, same module | Isolated failures, parallel pipelines | More pipelines, cross-region links through data sources | Most production setups |
| Impersonation from a human or CI | No keys, clear audit trail | Needs IAM setup | Default choice |
| WIF in CI | No secret exists at all | More one-time setup | Any CI pipeline |
| JSON key | Works everywhere | Long-lived, leaks | Practically never. Block key creation with the org policy `iam.disableServiceAccountKeyCreation` |
| Provider in module | Quick | Breaks removal, hidden settings | Never in reusable modules |
| Mirror | Works offline, resilient, auditable | You maintain it | Locked-down or regulated networks |

### Failure modes and blast radius

- **Wrong identity applies to prod.** A laptop with prod credentials runs a dev config. Mitigate with separate SAs per environment, and short sessions.
- **Provider upgrade changes behaviour.** Mitigate with the lock file, a PR that bumps it, and a plan review.
- **Alias typo sends a resource to the wrong region.** Mitigate with plan review and a `precondition` that checks a resource's location against an allow-list.
- **Impersonation permission missing.** Error `Permission 'iam.serviceAccounts.getAccessToken' denied`. Fix the token creator role, not the code.
- **Checksum mismatch in CI.** Multi-platform lock file missing. Run `providers lock`.

### Limits

- No `for_each` on providers in Terraform (OpenTofu 1.9+ has it).
- Provider arguments must be known at plan time for reliable behaviour.
- A module cannot receive a provider whose name differs in a way that is not mapped in `providers`.

### Security

- Organisation policy to disable service account key creation.
- Least privilege per stack: the SA that applies networking should not be able to modify IAM on the whole org.
- Separate the *plan* identity (read-only) from the *apply* identity (write). CI can then run plans on pull requests from forks safely.
- Audit logs: impersonation shows who did what.

### Cost

Aliases and impersonation are free. The cost is in people time: more identities to manage. Mirrors cost a bucket or a small server.

### Anti-patterns

- `version = ">= 5"` with no lock file.
- Provider blocks inside modules.
- Cluster and workloads in one apply with provider settings that depend on the cluster.
- A single mega-SA with Owner on everything.
- Committing a lock file made only for your laptop's platform.

### What big teams do

A **platform team** owns a small set of identities per environment (for example `tf-network`, `tf-platform`, `tf-app`), each with narrow roles. Pipelines use WIF to impersonate them. Provider versions are bumped by a scheduled bot PR (Renovate or Dependabot) that includes the lock-file diff and a plan.

---

## 🧪 Hands-on

### Part A: local, free

```bash
cd 08-advanced-providers-aliases-and-auth
terraform init
terraform plan
```

✅ You should see `Plan: 6 to add`. Two resources at the root, two in each of the two module calls.

Now see which provider each resource used:

```bash
terraform apply
terraform state list
terraform providers
```

✅ `terraform providers` prints a tree. Look for lines like `provider[registry.terraform.io/hashicorp/local].secondary` under the root and under each module. You see the alias travelling into the module.

**What just happened?** Terraform recorded, per resource, **which provider configuration** created it. That record is why a module that "owns" a provider block cannot be removed cleanly.

Then see the functions:

```bash
terraform output
```

✅ `encoded_expression` is HCL text for the object, `decoded_tfvars` is `{ count = 3, project = "demo" }`.

Experiment: in `modules/writer/main.tf` change `provider = local.alt` to `provider = local.nope` and run `terraform validate`. You get an error about an undeclared alias.

### Part B: GCP, optional

Cost: two empty buckets, a few cents at most. Region `us-central1` and `us-east1`.

```bash
gcloud auth application-default login
cd gcp-example
terraform init
terraform plan  -var project_id=YOUR_SANDBOX_PROJECT
terraform apply -var project_id=YOUR_SANDBOX_PROJECT
```

✅ Two buckets, one per region. The output `primary_short_name` is the bucket name, produced by `provider::google::name_from_id`.

To try impersonation (needs the Token Creator role on the service account):

```bash
terraform plan -var project_id=YOUR_SANDBOX_PROJECT \
  -var deployer_sa_email=tf-deployer@YOUR_SANDBOX_PROJECT.iam.gserviceaccount.com
```

✅ The plan works. In Cloud Audit Logs the caller is now the service account.

---

## 🧹 Clean up

Part A:

```bash
terraform destroy
rm -rf out .terraform .terraform.lock.hcl terraform.tfstate*
```

Part B (do this, to avoid leftovers):

```bash
cd gcp-example
terraform destroy -var project_id=YOUR_SANDBOX_PROJECT
```

---

## ⚠️ Common mistakes

| Mistake | Fix |
|---|---|
| Quoting the alias: `provider = "google.dr"` | No quotes: `provider = google.dr` |
| `provider` block in a child module | Move it to the root, pass with `providers = {}` |
| Forgetting `configuration_aliases` | The module will not accept the extra provider |
| `>= x` provider constraints | Use `~>` and commit the lock file |
| Lock file made only on macOS | `terraform providers lock -platform=...` for all platforms |
| Using JSON keys "temporarily" | Use impersonation or WIF from day one |
| Provider settings that depend on resources made in the same apply | Split into two stacks |
| Looping a provider with `for_each` | Not supported. One stack per region, or OpenTofu 1.9+ |

---

## ✅ Check yourself

**1. How does a resource choose a non-default provider configuration?**
<details><summary>Answer</summary>
`provider = <name>.<alias>` on the resource, for example `provider = google.dr` (no quotes).
</details>

**2. What are `configuration_aliases` for?**
<details><summary>Answer</summary>
A module declares which extra provider configurations it expects the caller to pass in via `providers = {}`.
</details>

**3. Why is service account impersonation better than a key file?**
<details><summary>Answer</summary>
The token is short-lived, nothing long-lived can leak, audit logs show who impersonated, and access is controlled by IAM (Token Creator).
</details>

**4. What does `terraform init -upgrade` do, and what should happen after it?**
<details><summary>Answer</summary>
It picks the newest versions within your constraints and rewrites the lock file. You then review the lock-file diff, run a plan, and commit it in a PR.
</details>

**5. (Architect) Multi-region: aliases in one stack or one stack per region?**
<details><summary>Answer</summary>
Usually one stack per region from a shared module: smaller blast radius, independent pipelines, no alias boilerplate. Use aliases when two regions are tightly coupled and must change together (for example primary and replica).
</details>

**6. (Architect) Design authentication for 30 engineers and a CI system.**
<details><summary>Answer</summary>
No keys. Humans use their own identity with Token Creator on a plan-only SA; CI uses WIF to impersonate per-environment SAs (read-only for PR plans, write for apply on main). Key creation blocked by org policy. Separate SAs per layer (network, platform, app).
</details>

---

## 🎤 Interview questions

<details><summary>1. How do you pass a provider alias to a module?</summary>
Declare `configuration_aliases` in the module's `required_providers`, and in the caller use `providers = { local.alt = local.secondary }`.
</details>

<details><summary>2. Why should modules not define provider blocks?</summary>
Removal and destroy break because the provider config disappears with the module, the module cannot use `count`/`for_each`, and settings are hidden from the caller.
</details>

<details><summary>3. What is a provider lock file and should you commit it?</summary>
It pins exact provider versions and checksums. Commit it in root modules, not in reusable modules.
</details>

<details><summary>4. What is a provider-defined function?</summary>
A function shipped by a provider, called as `provider::name::func()`, available since Terraform 1.8.
</details>

<details><summary>5. How would you run Terraform in CI without secrets?</summary>
Workload Identity Federation: the CI job presents its OIDC token, GCP exchanges it for a short-lived token for a service account.
</details>

<details><summary>6. google vs google-beta?</summary>
Same codebase, beta exposes preview features. Pin both to the same version and use beta only when needed.
</details>

---

## 📚 Official docs

- [Provider configuration](https://developer.hashicorp.com/terraform/language/providers/configuration)
- [Providers within modules](https://developer.hashicorp.com/terraform/language/modules/develop/providers)
- [Dependency lock file](https://developer.hashicorp.com/terraform/language/files/dependency-lock)
- [Provider functions](https://developer.hashicorp.com/terraform/language/functions#provider-defined-functions)
- [CLI configuration (mirrors)](https://developer.hashicorp.com/terraform/cli/config/config-file)
- [Google provider: getting started and authentication](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/getting_started)

---

**Previous:** [07 - Lifecycle, dependencies and safe changes](../07-lifecycle-dependencies-and-safe-changes/Readme.md)  |  **Next:** [09 - Secrets, ephemeral values and state security](../09-secrets-ephemeral-values-and-state-security/Readme.md)
