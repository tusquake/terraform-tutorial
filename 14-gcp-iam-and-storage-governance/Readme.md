# GCP IAM and Storage Governance  🏗️

> Decide who may do what in GCP, choose the right kind of IAM resource in Terraform, and build storage that stays safe even when people make mistakes.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~55 min | **Cost:** free / small (two empty buckets and some service accounts; destroy at the end)

## 🧠 The big idea (real-world analogy)

Think of **keys to an office building**.

- A **key card system** has doors (resources), people (members) and **key types** (roles).
- Giving someone **one more key** is easy and harmless to everyone else. That is *additive* IAM.
- Saying **"these are the only people allowed through this door, throw away every other key"** is powerful and dangerous. That is *authoritative* IAM.
- A **temporary badge** that works only on weekdays or only for one floor is an IAM **condition**.
- A **vault with a time lock** that nobody can open before a date (not even the boss) is a bucket **retention policy**.

| Real world | Terraform / GCP |
|---|---|
| Door | A resource: project, bucket, service account |
| Person or robot | Member: `user:`, `group:`, `serviceAccount:` |
| Key type | Role, for example `roles/storage.objectViewer` |
| "Add one more key" | `*_iam_member` (additive) |
| "Only these keys exist for this key type" | `*_iam_binding` (authoritative per role) |
| "Only these keys exist at all" | `*_iam_policy` (authoritative for the whole resource) |
| Temporary or limited badge | IAM condition |
| Time-locked vault | Retention policy |

> ⚠️ **Where the analogy breaks:** in a real building, taking a key away is slow and visible. In GCP, an authoritative resource can delete **every other grant in one apply**, including the ones that keep production alive.

## 🤔 Why does this matter at scale?

- A new engineer picks `google_project_iam_policy` because it "looks like the main one". The next apply removes every other grant on the project, **including their own access**. Nobody can fix it without an organization admin.
- Two teams manage the same role with `iam_binding` in two different stacks. Each apply removes the other team's members. This flip-flop can go on for weeks.
- A service account key is created "just for testing". It leaks in a repository. It never expires.
- A bucket with a lifecycle rule deletes real data because someone changed the age from 365 to 3.
- An audit asks "who can read this bucket?" and the answer is spread over five stacks and a lot of console clicks.

## ⚡ In one minute

- IAM in Terraform comes in **three flavors** with different power: **member** (add one), **binding** (own one role), **policy** (own everything).
- Default to **member**. Use **binding** only when exactly one stack owns that role. Avoid **policy**.
- Prefer **groups** over individual users.
- Use **conditions** for time limits and narrow scopes.
- Use **custom roles** only when predefined roles give too much.
- Machines should use **service accounts with Workload Identity Federation (WIF)**, not keys.
- Buckets: turn on **uniform access**, **public access prevention**, **versioning** and a sensible **retention** and **lifecycle** design. Use **CMEK** when rules say so.
- Back it up with **organization policy** so mistakes are blocked even outside Terraform.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Member (principal)** | Who gets access: user, group, service account, or a federated identity. |
| **Role** | A named bundle of permissions. |
| **Permission** | One allowed action, like `storage.objects.get`. |
| **IAM policy** | The full list of "who has which role" on a resource. |
| **Binding** | One line of a policy: a role plus its members. |
| **Additive** | Adds a grant. Leaves other grants alone. |
| **Authoritative** | Replaces what is there. Anything not in Terraform is removed. |
| **IAM condition** | An expression that must be true for the grant to apply. |
| **Custom role** | A role you define with a list of permissions. |
| **Service account (SA)** | An identity for software, not a person. |
| **Impersonation** | Acting as a service account without a key. |
| **WIF** | Workload Identity Federation: outside systems (GitHub, AWS) get short-lived tokens in exchange for their own identity. |
| **Retention policy** | Objects cannot be deleted or replaced until they reach a minimum age. |
| **CMEK** | Customer-managed encryption key (a Cloud KMS key you control). |
| **Organization policy** | A guardrail set at org, folder or project that blocks certain settings. |

## 🛠️ Before you start

This module **assumes you already know**:

- Terraform basics: providers, resources, variables, outputs, `for_each`, `dynamic` blocks.
- What a project, a bucket and a service account are in GCP.
- Basic IAM vocabulary: member, role.

You need Terraform `>= 1.9`, a GCP **sandbox project**, and `gcloud` logged in. Your user needs rights to create buckets, service accounts and custom roles (owner is easiest in a sandbox).

💰 **Cost:** essentially free. Two empty buckets, a few service accounts and a custom role. Destroy at the end anyway.

The code is in this folder.

## 1. Three flavors of IAM resource

Every resource type that has IAM (project, folder, organization, bucket, service account, dataset...) usually offers the same three resources. Here they are for a bucket:

```hcl
# 1. MEMBER: add one grant
resource "google_storage_bucket_iam_member" "reader" {
  bucket = google_storage_bucket.governed.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.reader.email}"
}

# 2. BINDING: own the whole member list of ONE role
resource "google_storage_bucket_iam_binding" "viewers" {
  bucket  = google_storage_bucket.authoritative.name
  role    = "roles/storage.objectViewer"
  members = ["serviceAccount:${google_service_account.reader.email}"]
}

# 3. POLICY: own EVERYTHING on this bucket (shown for learning, not in our code)
data "google_iam_policy" "all" {
  binding {
    role    = "roles/storage.objectViewer"
    members = ["serviceAccount:${google_service_account.reader.email}"]
  }
}

resource "google_storage_bucket_iam_policy" "all" {
  bucket      = google_storage_bucket.authoritative.name
  policy_data = data.google_iam_policy.all.policy_data
}
```

The key difference is what Terraform does about grants **it does not know**:

| Resource | Terraform manages | A grant added in the console |
|---|---|---|
| `_iam_member` | Exactly one (role, member) pair | **Left alone** |
| `_iam_binding` | One role and its full member list | **Removed** if it is in that role |
| `_iam_policy` | The whole policy | **Removed**, whatever the role |

Another way to picture it:

```text
Existing grants on the bucket:
  objectViewer : alice, bob, ci-bot
  objectAdmin  : carol

member(objectViewer, dave)   -> viewer: alice, bob, ci-bot, dave      admin: carol
binding(objectViewer, [dave]) -> viewer: dave                          admin: carol
policy({objectViewer: [dave]})-> viewer: dave                          admin: (gone)
```

### The rules that keep teams safe

1. **Never mix** authoritative and additive resources for the **same role on the same resource**. They fight forever.
2. **Never use `_iam_policy` on a project, folder or organization** unless you are an automated bootstrap with a break-glass plan. It can remove your own access.
3. **One owner per binding.** If two stacks must grant the same role to different people, both use `_iam_member`.
4. Prefer **groups**. Then access reviews are about group membership, not Terraform diffs.
5. Not every IAM resource looks the same everywhere. Some products have extra `_iam_audit_config` resources and other rules. Check the docs for each.

> 💡 Why use authoritative at all? Because it **detects and fixes drift**. For something like "who may read the finance bucket", you want a hand-added grant to disappear at the next apply. Use binding there. Use member when you do not care about outsiders, such as a shared project with many hands.

## 2. Conditions: a grant with a limit

```hcl
resource "google_storage_bucket_iam_member" "report_viewers" {
  for_each = var.report_viewers

  bucket = google_storage_bucket.governed.name
  role   = "roles/storage.objectViewer"
  member = each.value

  condition {
    title       = "only-reports-prefix"
    description = "Read objects under reports/ only"
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.governed.name}/objects/reports/\")"
  }
}
```

Line by line:

- `for_each = var.report_viewers`: one grant per member.
- `condition { ... }`: the grant applies only when the expression is true.
- `expression`: written in CEL (Common Expression Language). Here, only objects whose name starts with `reports/`.

Useful conditions:

- **Time-boxed access:** `request.time < timestamp("2027-01-31T00:00:00Z")`. Access expires by itself.
- **Prefix access:** like above, only on buckets with uniform access.
- **Resource tags:** grant only on resources with a given tag (check docs).

Things to know:

- Conditions only work on **resources that support them**, and some roles do not accept them. Check the docs for the resource.
- Buckets must have **uniform bucket-level access** for conditions to work. ACLs bypass IAM, so uniform access is not optional for governance.
- A conditional binding and an unconditional one for the same role and member are **different grants**. Terraform handles them as separate, but mixing them in one `iam_binding` is confusing. Use `_iam_member` with conditions.
- The condition `title` is part of the identity of the grant. Changing it **replaces** the grant.

## 3. Custom roles

```hcl
resource "google_project_iam_custom_role" "object_writer" {
  role_id     = "tfGovObjectWriter${random_id.suffix.hex}"
  title       = "Tutorial object writer"
  description = "Create objects and read their metadata. Cannot delete or overwrite."
  permissions = [
    "storage.objects.create",
    "storage.objects.get",
    "storage.objects.list",
  ]
}
```

- The writer can add and list objects, but not delete or overwrite. Predefined `roles/storage.objectCreator` is similar; we use a custom role to show the shape.
- **Role ids are sticky.** When you delete a custom role, it goes into a soft-deleted state for a while. You may not be able to recreate a role with the same id right away. That is why our id includes a random suffix, and why a rename in real code is a bigger deal than it looks.
- Custom roles can be created at **project** or **organization** level. Organization roles are reusable across projects.
- **Maintenance cost:** Google adds new permissions to predefined roles over time. Your custom role does **not** get them. That is good for least privilege, and bad when a feature quietly stops working. Own the list.
- Not every permission can go into a custom role. The provider and the API will tell you. Check the docs.

When to use which:

| Need | Use |
|---|---|
| A common job (read objects) | The **predefined role**. Least work. |
| A predefined role is too wide, and it matters | A **custom role**, with a review process |
| Too many custom roles | A smell. You may be fighting the role design. |

## 4. Service accounts without keys

A **service account** is a robot identity. Rules of thumb:

- One service account **per workload**. Name it after the job.
- Give it **only the roles it needs**, on the **smallest resource** that works (a bucket, not the project).
- **Never create keys** if you can avoid it. A key is a password that never expires.
- Humans act as a service account by **impersonation**:

```hcl
resource "google_service_account_iam_member" "operators_impersonate_reader" {
  for_each = var.operators

  service_account_id = google_service_account.reader.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = each.value
}
```

- Operators get **Token Creator** on the service account. They then run commands as it with `--impersonate-service-account`. Audit logs show who did it.
- Systems outside GCP (GitHub Actions, AWS, another cloud) use **Workload Identity Federation**. They show a signed token from their own system, GCP checks it against a pool and provider, and returns a short-lived access token. Module 18 builds this for GitHub.
- Workloads **inside** GCP (VMs, Cloud Run, GKE) get a service account by attaching it. On GKE, **Workload Identity** links a Kubernetes service account to a Google one (module 15).

### The dangerous roles

Some roles let a member **become** someone else or **raise their own power**:

- `roles/iam.serviceAccountTokenCreator`
- `roles/iam.serviceAccountUser`
- `roles/iam.serviceAccountKeyAdmin`
- `roles/resourcemanager.projectIamAdmin` (and the same at folder or org level)
- `roles/owner`, `roles/editor`

Treat granting these like handing out the master key. Put them behind a review, and flag them in policy checks (module 17).

## 5. Bucket design for governance

```hcl
resource "google_storage_bucket" "governed" {
  name     = "${var.bucket_prefix}-gov-${random_id.suffix.hex}"
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }
  # ... retention, lifecycle, optional CMEK
}
```

The baseline that every bucket should have:

| Setting | Why |
|---|---|
| `uniform_bucket_level_access = true` | One access system (IAM). No hidden per-object ACLs. Required for IAM conditions. |
| `public_access_prevention = "enforced"` | The bucket can never be made public, even by mistake. |
| `versioning` | A deleted or overwritten object can be recovered. |
| Labels | Owner and cost center, for audits and billing. |
| Location chosen on purpose | Data residency and latency. It cannot be changed later (see below). |

### Retention versus versioning versus soft delete

These look alike but protect against different things:

| Feature | Protects against | Notes |
|---|---|---|
| **Versioning** | Overwrite and delete by accident | Old versions cost money until a lifecycle rule removes them. |
| **Soft delete** | Delete of objects (recovery window) | A bucket setting with a default retention window. Check the docs for the current default and cost. |
| **Retention policy** | Anyone deleting early, including admins | Objects cannot be deleted or replaced until the age is reached. |
| **Locked retention** | Even you changing your mind | **A locked policy can never be shortened or removed.** The bucket cannot be deleted until every object ages out. |

```hcl
dynamic "retention_policy" {
  for_each = var.retention_days > 0 ? [var.retention_days] : []

  content {
    retention_period = retention_policy.value * 86400
    is_locked        = false
  }
}
```

- `retention_period` is in **seconds**, so days times 86400.
- `is_locked = false` on purpose. **Setting `true` is a one-way door.** Do it only for real compliance needs, and only after review.
- Retention blocks `terraform destroy` too. A sandbox with retention cannot be cleaned until objects age out. That is why our default is `0`.

### Lifecycle rules

```hcl
lifecycle_rule {
  condition { age = 90 }
  action {
    type          = "SetStorageClass"
    storage_class = "NEARLINE"
  }
}

lifecycle_rule {
  condition { days_since_noncurrent_time = 30 }
  action { type = "Delete" }
}
```

- After 90 days, move objects to a cheaper class.
- Delete **old versions** 30 days after they stop being the current one.
- The scary part: a lifecycle rule is **automatic deletion code**. Review changes to `age` as carefully as you review a `DROP TABLE`.

### CMEK (customer-managed keys)

```hcl
dynamic "encryption" {
  for_each = var.kms_key_id == null ? [] : [var.kms_key_id]

  content {
    default_kms_key_name = encryption.value
  }
}
```

- By default, Google encrypts everything with Google-managed keys. CMEK means **you** control the key in Cloud KMS.
- Reasons to use CMEK: a rule requires it, or you want a "kill switch" (disable the key and the data becomes unreadable).
- Reasons not to: more moving parts. If you lose or destroy the key, **the data is gone**.
- The **Cloud Storage service agent** of the project needs the `roles/cloudkms.cryptoKeyEncrypterDecrypter` role on the key. This is the most common CMEK setup failure.
- KMS key rings and keys **cannot be deleted**, only their versions can be destroyed. Do not create them in throwaway tests carelessly. They stay in the project.

### What cannot change without replacement

- A bucket's **name** and **location**. Changing them means a new bucket, and **a plan that says "must be replaced" on a bucket full of data is a stop sign**. Add `lifecycle { prevent_destroy = true }` to important buckets (module 07) and keep `force_destroy = false`.
- Our code sets `force_destroy = true` because it is a sandbox. Never copy that to real data.

## 6. Organization policy: the safety net behind Terraform

IAM says who **may** do things. **Organization policy** says what **can never** be done, whoever you are. Some useful constraints:

| Constraint | Effect |
|---|---|
| `iam.disableServiceAccountKeyCreation` | Nobody can create service account keys. |
| `storage.publicAccessPrevention` | Buckets cannot be public. |
| `storage.uniformBucketLevelAccess` | Buckets must use uniform access. |
| `gcp.resourceLocations` | Resources can only be created in allowed locations. |
| `iam.allowedPolicyMemberDomains` | Only identities from your domains can be granted access. |

In Terraform (needs an organization or folder; not in our sandbox code):

```hcl
resource "google_org_policy_policy" "no_sa_keys" {
  name   = "projects/${var.project_id}/policies/iam.disableServiceAccountKeyCreation"
  parent = "projects/${var.project_id}"

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}
```

Check the docs for the exact constraint names and the arguments of `google_org_policy_policy` in your provider version. Module 11 sets these at the landing-zone level, and module 17 shows how to check them in a plan before they are even applied.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| `_iam_member` | Safe. Many stacks can coexist. | Does not remove stray grants. Drift stays unseen. | Default. Shared resources. |
| `_iam_binding` | Detects and fixes drift for a role. | Any other writer of that role is erased. | One team owns the role on that resource. |
| `_iam_policy` | Total control. | Can lock everyone out. Needs every grant listed. | Rare. Tiny, fully owned resources. |
| Grants to users | Simple at first. | Hard to audit. Joiners and leavers need code changes. | Almost never. |
| Grants to **groups** | Access reviews outside Terraform. Few diffs. | Need group management and sync. | Default for humans. |
| Predefined roles | Maintained by Google. | May be wider than needed. | Default. |
| Custom roles | Exact permissions. | You maintain them. Sticky ids. | Where least privilege is a real requirement. |
| Google-managed encryption | Zero effort. | Less control. | Default. |
| CMEK | Control and kill switch. | Key lifecycle risk, more setup. | Rules require it. |

### Failure modes and blast radius

- **Authoritative policy on a project:** lock-out of everyone. Blast radius: the whole project. Mitigation: use members, keep a break-glass admin group outside Terraform, require reviews.
- **Two owners of one role:** infinite flip-flop. Mitigation: one owner per binding (a code ownership file helps).
- **Lifecycle or retention edit:** quiet data loss or an impossible-to-delete bucket.
- **Bucket replaced:** data loss unless versioned and copied. Mitigation: `prevent_destroy`, plan review, policy checks for "replace" on buckets.
- **Locked retention in a test:** a bucket you cannot remove for years.
- **Deleted custom role:** every grant using it breaks. Permissions vanish quietly.
- **Lost CMEK key:** the data is unreadable forever.

### Limits and quirks

- IAM policy changes are **eventually consistent**. A grant may take a minute (sometimes longer) to be effective. Pipelines that grant and then immediately use may need a wait or a retry. This is a common source of flaky applies.
- There are limits on bindings per policy and members per binding. Using groups keeps you far from them. Check the quotas page for current numbers.
- Role changes in the console are invisible to Terraform until a plan. Run drift detection (module 18).

### Security checklist

- No service account keys. Organization policy enforces it.
- WIF for CI. Impersonation for humans.
- Dangerous roles (token creator, IAM admin, owner, editor) trigger a review.
- Buckets: uniform access and public access prevention on by default, enforced by a module and by organization policy.
- Logging: Cloud Audit Logs (data access logs where needed) to a protected sink (module 11).

### Cost

- Versioning keeps old copies. Without a lifecycle rule that deletes non-current versions, the bill grows forever.
- Nearline, Coldline and Archive have **minimum storage durations** and retrieval fees. Moving data in and out too soon costs more than staying put.
- CMEK adds a small KMS cost per key and per operation.

### Anti-patterns

- `roles/editor` or `roles/owner` for a CI service account "to make it work".
- `google_project_iam_policy`.
- Service account keys stored in CI secrets.
- Buckets with ACLs on.
- Same role managed by member **and** binding in different stacks.
- `force_destroy = true` outside a sandbox.
- One mega-stack that owns all IAM for the organization with no code ownership.

### What big teams do

- Use the Cloud Foundation Toolkit and fabric IAM modules to keep these patterns uniform (module 11 mentions them).
- Grant roles to **groups** managed by an identity team. Terraform holds the group-to-role mapping, not the people.
- Keep an **IAM module** with safe defaults and a policy check in CI that rejects `_iam_policy`, primitive roles, and public principals (`allUsers`, `allAuthenticatedUsers`).
- Review dangerous roles with a separate approval rule.
- Run IAM Recommender and policy analysis to remove unused access.

## 🧪 Hands-on

> 💰 Essentially free. Replace `YOUR_PROJECT_ID`. Run everything from this folder.

1. **Init and validate.**

   ```bash
   terraform init
   terraform validate
   ```

   ✅ You should see `Success! The configuration is valid.`

2. **Apply.**

   ```bash
   terraform apply -var project_id=YOUR_PROJECT_ID
   ```

   Type `yes`.

   ✅ You should see outputs for two bucket names, a service account email and a custom role id.

   **What just happened?** Terraform created two buckets, two service accounts, a custom role, the grants, and one object. The first bucket got an additive grant. The second got an authoritative binding.

3. **See the difference between member and binding.** Add a stray grant by hand on **both** buckets. Use any service account you control (create one in the console if needed) in place of `YOUR_OTHER_SA_EMAIL`:

   ```bash
   B1=$(terraform output -raw governed_bucket)
   B2=$(terraform output -raw authoritative_bucket)
   gcloud storage buckets add-iam-policy-binding gs://$B1 --member=serviceAccount:YOUR_OTHER_SA_EMAIL --role=roles/storage.objectViewer
   gcloud storage buckets add-iam-policy-binding gs://$B2 --member=serviceAccount:YOUR_OTHER_SA_EMAIL --role=roles/storage.objectViewer
   ```

   Now plan:

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID
   ```

   ✅ You should see **one change**: the `google_storage_bucket_iam_binding.viewers` resource wants to remove the member you added by hand. The `_iam_member` bucket shows **no change** for strays.

   **What just happened?** The binding owns the full member list for `objectViewer` on that bucket, so Terraform sees the extra member as drift. The additive member only cares about its own grant.

4. **Try a conditional grant.** Pass a viewer (use an account you control):

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID -var 'report_viewers=["serviceAccount:YOUR_OTHER_SA_EMAIL"]'
   ```

   ✅ You should see a new `google_storage_bucket_iam_member.report_viewers[...]` with a `condition` block. Do not worry about applying it.

5. **See what a retention policy does to a plan** (do not apply):

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID -var retention_days=7
   ```

   ✅ You should see an in-place update on the governed bucket that adds `retention_policy` with `retention_period = 604800`. This is why changes like this need review: it limits deleting for a week.

6. **Fix the drift.** Run `terraform apply -var project_id=YOUR_PROJECT_ID` and confirm the stray member on the second bucket is removed.

## 🧹 Clean up

```bash
terraform destroy -var project_id=YOUR_PROJECT_ID
```

✅ You should see `Destroy complete!`. The default `retention_days = 0` and `force_destroy = true` make it work. If you tried a non-zero retention and applied it, objects may block deletion until they age out. That is the lesson. Also check that no stray custom roles remain (`gcloud iam roles list --project YOUR_PROJECT_ID --show-deleted`).

## ⚠️ Common mistakes

1. Using `_iam_policy` where `_iam_member` was meant.
2. Mixing `_iam_binding` and `_iam_member` on the same role of the same resource.
3. Granting roles to individual users that should be groups.
4. Creating service account keys "temporarily".
5. Locking a retention policy in a test.
6. Using `force_destroy = true` on real buckets.
7. Forgetting the KMS permission for the storage service agent when enabling CMEK.
8. Reusing a deleted custom role id right away.
9. Granting and using in the same apply and getting a flaky "permission denied" (IAM consistency delay).
10. Changing a bucket's `location` and being surprised by a replace.

## ✅ Check yourself

**Practitioner**

1. What does `google_storage_bucket_iam_binding` do to a member added in the console with the same role?

<details><summary>Answer</summary>
It removes it at the next apply. A binding owns the full member list for that role on that resource.
</details>

2. Why must buckets with IAM conditions use uniform bucket-level access?

<details><summary>Answer</summary>
With ACLs enabled, object ACLs can grant access that IAM and its conditions never see. Uniform access turns off ACLs so IAM is the only gate.
</details>

3. You deleted a custom role and want to recreate one with the same id. What may go wrong?

<details><summary>Answer</summary>
Deleted custom roles stay in a soft-deleted state for a while, and the id may not be reusable right away. Plan for new ids, or undelete the role.
</details>

4. A bucket has a **locked** retention policy and the team now wants to delete it. What are the options?

<details><summary>Answer</summary>
None quick. A locked policy cannot be shortened or removed, and the bucket cannot be deleted until all objects reach their retention age. The only way out is to wait, or in extreme cases delete the entire project. This is why locking needs a review.
</details>

**Architect**

5. Two platform teams both need to grant `roles/bigquery.dataViewer` on one shared dataset. How do you design it?

<details><summary>Answer</summary>
Both use additive `_iam_member` resources, or better, both put people in **groups** and one team owns the single binding to those groups. Never two authoritative bindings for the same role. Add a code-owner rule so only one stack manages that role, and a policy check in CI that flags duplicate bindings.
</details>

6. Design the IAM approach for 200 projects and 50 teams.

<details><summary>Answer</summary>
Groups per team and function, managed by an identity system. A small number of reviewed Terraform modules map groups to roles at **folder** level (inherit down) with additive resources. Authoritative bindings only for sensitive roles at a single owner. WIF for CI. Organization policies block keys, public buckets and foreign domains. Dangerous roles need extra approval. Periodic IAM Recommender cleanups and drift detection catch what slips through.
</details>

## 🎤 Interview questions

<details><summary>1. Explain the difference between iam_policy, iam_binding and iam_member.</summary>

Policy owns the whole IAM policy of a resource. Binding owns one role's members. Member adds one (role, member) pair and leaves everything else alone. The more authoritative, the more drift it fixes and the more it can destroy.
</details>

<details><summary>2. How would you give a CI system access to GCP without a key?</summary>

Workload Identity Federation: a pool and provider trust the CI system's OIDC tokens, restricted by attribute conditions (repository, environment). The CI job exchanges its token for a short-lived credential and impersonates a service account that has the minimum roles.
</details>

<details><summary>3. What is an IAM condition and when would you use one?</summary>

An expression attached to a grant that must be true for it to apply. Use it for time-limited access, prefix-limited bucket access, or tag-scoped access. It must be supported by the resource and role.
</details>

<details><summary>4. How do you make sure no one makes a bucket public?</summary>

Set `public_access_prevention = "enforced"` in the module, add an organization policy for the same constraint (so console and scripts are blocked too), and check plans in CI for `allUsers` and `allAuthenticatedUsers`.
</details>

<details><summary>5. Retention policy versus object versioning?</summary>

Versioning keeps old copies after overwrites or deletes, so you can restore. Retention stops deletion and overwrite before a minimum age for everyone. Retention is about compliance, versioning is about recovery.
</details>

<details><summary>6. What is dangerous about custom roles?</summary>

You maintain them. New permissions that Google adds to predefined roles do not appear in yours, which can silently break features. Ids are sticky after deletion, and deleting a role breaks every grant that uses it.
</details>

## 📚 Official docs

- IAM overview: https://cloud.google.com/iam/docs/overview
- IAM conditions: https://cloud.google.com/iam/docs/conditions-overview
- Custom roles: https://cloud.google.com/iam/docs/creating-custom-roles
- Workload Identity Federation: https://cloud.google.com/iam/docs/workload-identity-federation
- Cloud Storage retention, soft delete and versioning: https://cloud.google.com/storage/docs/object-lock
- Customer-managed encryption keys for Cloud Storage: https://cloud.google.com/storage/docs/encryption/customer-managed-keys
- Organization policy constraints: https://cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints
- Provider IAM overview (member, binding, policy): https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket_iam

**Previous:** [13-gcp-compute-patterns-mig-and-rollouts](../13-gcp-compute-patterns-mig-and-rollouts/Readme.md)  |  **Next:** [15-gke-production-with-terraform](../15-gke-production-with-terraform/Readme.md)
