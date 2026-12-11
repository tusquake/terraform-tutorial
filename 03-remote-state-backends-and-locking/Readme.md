# Remote State Backends and Locking  🏗️

> A shared team needs one shared, locked, versioned, access-controlled home for state. This lesson builds it on Google Cloud Storage and shows how stacks safely share data.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~70 min | **Cost:** local part free; optional GCS part is a few cents (destroy at the end)

---

## 🧠 The big idea (real-world analogy)

Think of a **shared kitchen whiteboard** that says what is in the fridge and what is being cooked.

- Only **one cook** may write on the board at a time. A "WRITING" sign hangs on the board while someone uses the marker. That is the **lock**.
- The board is photographed every night. If a vandal wipes it, you restore yesterday's photo. That is **versioning**.
- Only the kitchen staff have a key to the room. That is **access control**.
- Other restaurants (other teams) sometimes need to know what you cook. You can give them a **menu card** (a published contract) or let them read your **whole whiteboard** (including the secret recipes).

| Analogy | Terraform term |
|---|---|
| The whiteboard | State file in a **backend** (here: GCS bucket) |
| "WRITING" sign | State lock (a lock object in the bucket) |
| Nightly photo | Object versioning and soft delete |
| Key to the room | IAM on the bucket |
| Menu card | A stack's **outputs as a contract** |
| Reading the whole board | `terraform_remote_state` (reads all of the other stack's state) |

> 💡 **Where the analogy breaks:** if a cook walks out holding the marker, the sign stays up forever. A crashed Terraform run can leave a **stale lock**. Someone must remove it on purpose with `force-unlock`.

---

## 🤔 Why does this matter at scale?

What goes wrong without a well-designed backend:

- State lives on a laptop. The laptop dies, or the person goes on holiday, and nobody can change production.
- Two engineers apply at once. Both read the old state, both write. One set of changes is lost from state but still exists in the cloud: **orphans and duplicates**.
- The state bucket has no versioning. A bad push overwrites the only copy.
- Everyone has admin on the bucket. An intern can read the production database password out of state.
- Team B reads Team A's state with `terraform_remote_state`, which gives Team B read access to **all** of Team A's secrets, and welds Team B's code to Team A's internal resource names.
- A backend move is done in a hurry with `-reconfigure`, state is silently **not copied**, and the next plan tries to create everything again.

---

## ⚡ In one minute

- A **backend** decides where state is stored and whether it is locked. The `gcs` backend stores state as an object in a bucket.
- GCS locking is **built in** (no extra database). It creates a small `.tflock` object. Creation is atomic, so only one run can win.
- Turn on **object versioning** and **soft delete** on the bucket. This is your undo button.
- A `backend` block **cannot use variables**. Use **partial configuration** (`-backend-config`) for per-environment values.
- To change backend: edit the block, run `terraform init -migrate-state`. `-reconfigure` does **not** copy state.
- To share data between stacks, prefer **outputs published as a deliberate contract** or **data sources that look up real objects**. Use `terraform_remote_state` knowing its cost.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Backend** | The part of Terraform that stores state and runs operations. |
| **GCS** | Google Cloud Storage, Google's object store. |
| **Lock** | A marker that says "a run is using this state". |
| **Stale lock** | A lock left behind by a run that crashed. |
| **Partial configuration** | Leaving some backend settings out of code and passing them at `init`. |
| **Prefix** | A folder-like path inside the bucket where a stack's state lives. |
| **Object versioning** | The bucket keeps old copies of an object when it is overwritten or deleted. |
| **Soft delete** | Deleted objects stay recoverable for a set time. |
| **CMEK** | Customer-managed encryption key: you control the key in Cloud KMS. |
| **Contract** | The promised set of outputs another stack may rely on. |
| **Impersonation** | Acting as a service account using your own login, without a downloaded key. |

---

## 🛠️ Before you start

This lesson **assumes you already know**:

- What a backend block is and that state can live remotely.
- `terraform init`, `plan`, `apply`.
- Basic GCP: a project, a bucket, a service account, `gcloud auth application-default login`.
- Outputs and the idea of one stack reading another's values.

**Cost:**

- **Part A (local)** is free. It uses `random`, built-in `terraform_data`, and a local backend.
- **Part B (GCS, optional)** needs a sandbox GCP project and creates one bucket. State files are a few kilobytes. Cost is a few cents at most. **Destroy at the end.**

Files in this folder:

| File | Purpose |
|---|---|
| `main.tf` | The **producer** stack (publishes a `contract` output). |
| `consumer/main.tf` | A **consumer** stack that reads that contract with `terraform_remote_state`. |
| `backend.tf.example` | A GCS backend block using partial configuration. |
| `bootstrap/` | Creates the state bucket (versioning, lifecycle, soft delete, optional CMEK, IAM). |

---

## 1. What a backend does

A backend has two jobs:

1. **Storage**: read state before a run, write state after.
2. **Locking** (if supported): stop two runs from writing at once.

Some backends also **run** the operation remotely (HCP Terraform). Most (including `gcs`) only store.

Common backends today:

| Backend | Storage | Locking | Notes |
|---|---|---|---|
| `local` | file on disk | file lock on that machine only | Fine alone. Useless for teams. |
| `gcs` | Google Cloud Storage object | Yes, native, via a `.tflock` object | Our choice here. |
| `s3` | AWS S3 | Native lockfile with `use_lockfile = true` (Terraform 1.10+). The older DynamoDB table method is being phased out. | Check current docs. |
| `azurerm` | Azure Blob | Blob lease | |
| `cloud` (HCP Terraform / Terraform Enterprise) | Managed service | Yes | Also runs plans and applies remotely. |
| `http`, `pg`, `consul`, `kubernetes` | various | varies | Niche. |

---

## 2. The GCS backend in practice

### The smallest block

```hcl
terraform {
  backend "gcs" {
    bucket = "acme-tfstate"
    prefix = "platform/prod"
  }
}
```

- `bucket`: the bucket name. The bucket must already exist.
- `prefix`: a path inside the bucket. The state object is stored as `<prefix>/<workspace>.tfstate`. For the default workspace that is `platform/prod/default.tfstate`.

When a run is active, you also see `platform/prod/default.tflock` in the bucket. It disappears when the run ends.

### Authentication

The backend uses **Application Default Credentials (ADC)** unless you override:

| Method | How | Good for |
|---|---|---|
| ADC from `gcloud auth application-default login` | nothing in config | Developers |
| Environment credentials (CI with Workload Identity Federation) | nothing in config, ADC finds them | CI/CD (lesson 18) |
| `impersonate_service_account = "sa@proj.iam.gserviceaccount.com"` | backend argument | Humans acting as a limited service account, **no downloaded keys** |
| `credentials = "path-to-key.json"` | backend argument | Avoid. Long-lived keys are a liability |
| `access_token` | backend argument or `GOOGLE_OAUTH_ACCESS_TOKEN` | Short-lived tokens from a broker |

> 🔑 Prefer **impersonation** or **Workload Identity Federation**. A service account key file in a repo or a laptop is a standing security incident.

### Partial configuration: one code, many environments

Backend blocks **cannot reference variables or locals**. That is because Terraform must read the backend before it evaluates anything else. So you cannot write `bucket = var.bucket`.

Instead, leave values out of the block and pass them at init:

```hcl
terraform {
  backend "gcs" {}
}
```

```bash
terraform init \
  -backend-config="bucket=acme-tfstate" \
  -backend-config="prefix=platform/prod"
```

You can also use a file: `-backend-config=prod.gcs.hcl` containing `bucket = "..."` and `prefix = "..."` (keep such files out of `.tfvars` naming, they are plain HCL).

The chosen settings are remembered in `.terraform/terraform.tfstate` (the backend cache from lesson 01). That file is not your state.

### Encryption

All GCS objects are encrypted at rest by Google by default. Your options:

| Level | What | When |
|---|---|---|
| Google-managed (default) | Nothing to do | Baseline, low risk |
| **CMEK** on the bucket (`default_kms_key_name`) | You control and can disable the key in Cloud KMS | Compliance, ability to "cut the key" |
| `kms_encryption_key` in the backend | Terraform asks GCS to encrypt the state object with a specific KMS key | If you do not set a bucket default |
| `encryption_key` in the backend | A customer-supplied key (CSEK), base64, 32 bytes | Rare. You must guard the raw key |

Remember: encryption at rest **does not** hide state from anyone with `storage.objects.get`. Authorised readers see plain text. Encryption protects against disk-level exposure, not against over-broad IAM.

---

## 3. How locking works (and what "stuck" means)

### The mechanism

On `plan`, `apply`, `destroy` and most state commands:

1. Terraform tries to **create** `<prefix>/<workspace>.tflock` using a "create only if it does not exist" condition.
2. If creation succeeds, you hold the lock. The object contains a small JSON note: lock ID, who, when, which operation.
3. If it fails, Terraform prints "Error acquiring the state lock" and shows that note. It waits only if you ask (`-lock-timeout=60s`).
4. When the run ends, Terraform deletes the object.

Because the creation is **atomic** on the server, two runs cannot both win. No separate database is needed.

```
Run A: create default.tflock ─► success ─► reads state ─► applies ─► writes state ─► delete lock
Run B:   create default.tflock ─► ALREADY EXISTS ─► "Error acquiring the state lock"
```

Sample error:

```
Error: Error acquiring the state lock

Lock Info:
  ID:        1733940000123456
  Path:      acme-tfstate/platform/prod/default.tflock
  Operation: OperationTypeApply
  Who:       alice@laptop
  Version:   1.15.8
  Created:   2026-12-11 10:15:03 UTC
```

### Useful flags

- `-lock-timeout=5m`: keep retrying for five minutes. Good in CI when two jobs may queue.
- `-lock=false`: **do not lock**. Almost never use it. (The one safe case: a read-only plan against a state nobody can write to.)

### Stale locks and `force-unlock`

If a run is killed (laptop closed, CI cancelled, network cut), the lock object may stay.

```bash
terraform force-unlock 1733940000123456
```

The ID comes from the error message. Before you run it:

1. Check the **Who** and **Created** fields. Is that person or job really gone?
2. Check your CI for a job still running.
3. Only then unlock.

> ⚠️ If you unlock while a real apply is still running, two writers run together. That is the exact corruption locking exists to prevent.

### A subtle point: even `plan` needs write access to the lock

Plan takes the lock too, so even a **read-only plan identity** needs permission to create and delete lock objects. If you give a "plan-only" CI account **read-only** on the bucket, its plans fail with a permission error on the `.tflock` object. Options: give it `roles/storage.objectUser` on the **state bucket** (it still cannot touch real infrastructure unless it has other roles), or use `-lock=false` for PR plans (accepting a read of possibly changing state). Most teams choose the first.

---

## 4. Protect the bucket (the bootstrap)

Who creates the bucket that stores state? **You do, with a tiny separate config** (the `bootstrap/` folder). This is the classic chicken-and-egg: Terraform needs a bucket before it can store state in one.

What the bootstrap bucket should have:

| Setting | Why |
|---|---|
| `versioning { enabled = true }` | Undo for overwrites and deletes. |
| Lifecycle rule on old versions (`num_newer_versions`, `with_state = "ARCHIVED"`) | Keep history without paying for it forever. |
| `soft_delete_policy` | Recover a deleted object for a set period. |
| `uniform_bucket_level_access = true` | Only IAM controls access, no per-object ACLs. |
| `public_access_prevention = "enforced"` | The bucket can never be made public. |
| Optional `encryption { default_kms_key_name = ... }` | CMEK. |
| `force_destroy = false` in real life | A mistaken destroy cannot wipe history. |
| Separate project for state | Different people and different quotas. |

Look at the real code in `bootstrap/main.tf`. Two small techniques worth noticing:

```hcl
dynamic "encryption" {
  for_each = var.kms_key_name == null ? [] : [var.kms_key_name]
  content {
    default_kms_key_name = encryption.value
  }
}
```

An **optional nested block**: zero items means the block does not exist, one item means it does. This is the right, non-abusive use of `dynamic` (lesson 06).

```hcl
resource "google_storage_bucket_iam_member" "writers" {
  for_each = var.state_writers
  bucket   = google_storage_bucket.tfstate.name
  role     = "roles/storage.objectUser"
  member   = each.value
}
```

Uses the **additive** `_iam_member` resource, so it does not remove other people's permissions (lesson 14 explains why this matters).

### What happens to the bootstrap state itself?

The bootstrap config creates the bucket, so its own state cannot live in it at first. Choices:

| Option | Pros | Cons |
|---|---|---|
| Keep the bootstrap state **local** and back it up carefully | Simple | A laptop-only file for your most critical bucket |
| Create the bucket, then **migrate** bootstrap state into the same bucket under its own prefix | One home for all state | Circular: if the bucket breaks, bootstrap is hard to run |
| Keep the bootstrap in a **separate project and bucket** managed by a tiny dedicated config | Clean separation | One more thing to run |
| Manage the bucket with a script (`gcloud`) outside Terraform | No circle | Drift from your standards |

Lesson 11 builds this into a full bootstrap (state bucket, service account, Workload Identity Federation).

---

## 5. Splitting state and workspaces

How you lay out prefixes is a design choice with long consequences.

```
gs://acme-tfstate/
├── org/foundation/default.tfstate          # folders, projects, org policies
├── network/prod/default.tfstate            # shared VPC, DNS
├── network/dev/default.tfstate
├── platform/gke-prod/default.tfstate
└── apps/payments/prod/default.tfstate
```

Rules of thumb:

1. **Path = who and what and where.** `team/layer/env` works for most.
2. **Split by lifecycle and owner**, not by resource type (lesson 19).
3. **Use directories and prefixes for environments, not workspaces, for anything important** (lesson 04 explains why workspaces share one backend config and one set of credentials, so a mistake in the active workspace is easy).
4. Give each state its own **identity** if you can: the service account that applies `network/prod` is not the one for `apps/payments/dev`.

If you do use workspaces on GCS, each workspace becomes `<prefix>/<workspace>.tfstate` in the same bucket.

---

## 6. Sharing data between stacks

Stack B (an app) needs the subnet ID created by stack A (the network). Three ways:

### Option 1: `terraform_remote_state`

```hcl
data "terraform_remote_state" "network" {
  backend = "gcs"

  config = {
    bucket = "acme-tfstate"
    prefix = "network/prod"
  }
}

locals {
  subnet_id = data.terraform_remote_state.network.outputs.subnet_id
}
```

What it really does: it **reads the whole other state file** and exposes the root module's **outputs**.

Problems:

- **Security**: to read it, B's identity needs read access to A's **entire state**, including secrets that A never output.
- **Coupling**: B depends on A's backend location and A's output names. A refactor in A breaks B.
- **Type safety**: you get whatever A output. If A changes the shape, B fails late.
- **Only root outputs**. Fine, but sensitive outputs are readable.

### Option 2: data sources (look up the real thing)

```hcl
data "google_compute_subnetwork" "main" {
  name    = "prod-main"
  region  = "us-central1"
  project = var.network_project_id
}
```

Pros: reads the **real** object, needs only normal GCP read permission, no state access. Cons: you must agree on a **naming convention** (or labels) and the object must exist already. Terraform has no graph edge between the stacks, so ordering is manual.

### Option 3: publish a contract on purpose

Stack A writes a small JSON object (or a parameter) that is **only** the values consumers need, and nothing else:

```hcl
# In stack A
resource "google_storage_bucket_object" "contract" {
  bucket       = var.contracts_bucket
  name         = "network/prod/contract.json"
  content_type = "application/json"
  content = jsonencode({
    contract_version = 1
    subnet_id        = google_compute_subnetwork.main.id
    region           = var.region
  })
}
```

```hcl
# In stack B
data "google_storage_bucket_object_content" "network" {
  bucket = var.contracts_bucket
  name   = "network/prod/contract.json"
}

locals {
  network = jsondecode(data.google_storage_bucket_object_content.network.content)
}
```

Pros: B sees **only** the contract. A can restructure freely as long as the contract holds. Cons: one more moving part to maintain.

| Option | Security | Coupling | Effort | Choose when |
|---|---|---|---|---|
| `terraform_remote_state` | Weakest (reads all of state) | Tight | Lowest | Same team owns both stacks, no secrets in A's state, speed matters |
| Data source lookup | Strong | Medium (naming convention) | Low | Cross-team, objects are discoverable in the cloud |
| Published contract | Strong | Loose, explicit versioning | Medium | Platform team serves many consumers |

### Outputs are an API

Whichever option you choose, treat **outputs as a public API**:

- Document each output with `description`.
- Never remove or rename one without a deprecation period.
- Include a `contract_version` if consumers will check it (see the local demo).
- Mark secrets `sensitive = true`, and better, do not output secrets at all.

---

## 7. Migrating between backends

You want to move from local state to GCS (or from one bucket to another).

1. Edit the `backend` block (or add the one that was missing).
2. Run:

```bash
terraform init -migrate-state
```

Terraform detects the old and new backends, shows both, and asks: "Do you want to copy existing state to the new backend?" Answer `yes`.

Flags to know:

| Flag | Meaning |
|---|---|
| `-migrate-state` | Copy state from the old backend to the new one. |
| `-reconfigure` | Use the new backend config and **ignore** the old. **No copy.** |
| `-force-copy` | Do not ask, assume yes (CI). |
| `-backend-config=...` | Supply partial settings. |

> 🪤 The classic trap: `init -reconfigure` after changing the bucket. It runs without error, but you now point at an **empty** state. `plan` wants to create everything. Always take a `state pull` backup first, and use `-migrate-state` when you want state to move.

Safe procedure:

1. Make sure nobody else is running Terraform on this stack.
2. `terraform state pull > backup.json` (store securely).
3. Change the backend block.
4. `terraform init -migrate-state`.
5. `terraform plan` must say **No changes**.
6. Tell the team to run `terraform init` (they will be asked to reconfigure).
7. Keep the old state for a while (bucket versioning), then delete it.

---

## 8. Access control for state

State access is **the most sensitive permission** in your Terraform setup. Anyone who can write state can change what Terraform believes. Anyone who can read it can read secrets.

A sensible split:

| Identity | Bucket role | Why |
|---|---|---|
| Platform admins (break glass) | `roles/storage.admin` on the bucket, with approval | Repair |
| CI apply identity per stack | `roles/storage.objectUser` on that **prefix only**, using an IAM **condition** on `resource.name` | Write own state |
| CI plan identity | Same objectUser (lock needs it), but no cloud permissions to change infra | PR plans |
| Developers | **None** on production state. They go through CI | No secret exposure |
| Auditors | Read on audit logs, not on state | See who accessed |

IAM conditions on object name prefix (for example `resource.name.startsWith("projects/_/buckets/acme-tfstate/objects/apps/payments/")`) let one bucket serve many teams with isolation. Check the IAM conditions docs for the exact syntax.

Turn on **Data Access audit logs** for Cloud Storage (data read and write) on the state bucket. Then "who read prod state at 3 a.m.?" has an answer.

---

## 🏗️ Architect's view

### Trade-offs

| Decision | Option | Pros | Cons | Choose when |
|---|---|---|---|---|
| Backend | `gcs` (self-run) | Cheap, simple, native lock, you control IAM | You operate and secure it | Google Cloud shops, small to mid scale |
| | HCP Terraform / TFE (`cloud` block) | Managed state, locking, runs, policy, SSO | Cost, vendor dependency | Want a platform with approvals and policy built in |
| Bucket count | One shared bucket + prefixes | Simple | Large shared blast radius for IAM mistakes | Small orgs |
| | Bucket per environment (or per team) | Strong isolation, separate IAM | More buckets to bootstrap | Production-grade |
| Project | State bucket in the workload project | Easy | Anyone with project access may reach state | Labs |
| | Dedicated "tooling" project | Tight control, separate audit | Extra project | Most real orgs |
| Env separation | Prefixes per env | Simple | One mistaken prefix in a flag | Small teams |
| | Separate buckets per env | Hard boundary | More plumbing | Prod vs non-prod |
| Cross-stack data | `terraform_remote_state` | Easy | Wide read, tight coupling | Same team, no secrets |
| | Data lookup or published contract | Least privilege, loose | Convention and upkeep | Cross-team |

### Failure modes and blast radius

| Failure | Impact | Mitigation |
|---|---|---|
| Stale lock | Pipelines blocked | `-lock-timeout`, runbook for `force-unlock` after check |
| State overwritten | Lost knowledge of resources | Versioning, soft delete, restore drill |
| Bucket deleted | **Every** stack in it | Deletion protection by IAM, `force_destroy = false`, retention policy, separate project |
| Bucket IAM too wide | Secret leak, rogue changes | Prefix conditions, audit logs, review quarterly |
| Wrong backend after `-reconfigure` | Plan wants to create everything, apply makes duplicates | Backup pull, use `-migrate-state`, read the first plan |
| Provider/credentials revoked mid-apply | Half-applied state | Short-lived credentials with enough lifetime, retry runbook (lesson 21) |

### Limits

- Terraform reads and writes the state object **whole**. GCS objects can be large, but speed and lock time grow. Split state long before it is huge.
- GCS has rate limits on writes to a single object. Terraform writes state after each resource in a long apply, which is normally fine.
- State object versions accumulate; set a lifecycle rule or the bucket grows.

### Security

- Least privilege, per prefix.
- No downloaded service account keys. Impersonation or WIF.
- Public access prevention and uniform bucket-level access on.
- CMEK if you must be able to revoke access cryptographically.
- Data Access audit logs on.
- Never put state in git. Never email it.
- Know that `sensitive = true` does not remove a value from state (lesson 09).

### Cost

Tiny: state objects are kilobytes to a few megabytes. Real cost is versions kept forever (fix with lifecycle) and the engineering time of operating many buckets.

### Anti-patterns

- Local state for shared infrastructure.
- `-lock=false` in CI.
- One giant state "because it was easy".
- `terraform_remote_state` used as the integration layer of the whole company.
- A service account key stored as a CI secret to access the state bucket.
- Using workspaces as the only boundary between prod and dev.
- Deleting `.tflock` objects by hand instead of `force-unlock` after checking.

### What big teams do

- A **tooling project** owned by the platform team holds the state buckets, versioned, soft delete on, audit logs on, CMEK where required.
- Bootstrap is code, run rarely, protected.
- One state per **layer per environment** with prefix-scoped IAM per pipeline identity.
- Cross-stack data goes through **data lookups or contracts**, with `terraform_remote_state` allowed only inside one team.
- Quarterly **restore drills**: delete a test state object, restore a version, confirm a clean plan.

---

## 🧪 Hands-on

### Part A: free and local

Work in this folder (`03-remote-state-backends-and-locking`).

#### A1. Apply the producer

```bash
terraform init
terraform apply -auto-approve
terraform output contract
```

✅ **You should see:** an object with `contract_version = 1`, a `platform_name` like `wise-owl`, and `region = "us-central1"`. A `terraform.tfstate` file now exists here.

#### A2. Read it from the consumer

```bash
cd consumer
terraform init
terraform apply -auto-approve
terraform output app_label
cd ..
```

✅ **You should see:** `"app-on-wise-owl-in-us-central1"` (your pet name will differ).

**What just happened?** The consumer's `terraform_remote_state` data source opened the producer's **entire** state file and exposed its outputs. Open `terraform.tfstate` and notice how much more is in it than the contract. Anyone who can run the consumer can read all of it.

#### A3. Break the contract on purpose

Edit `main.tf`. In the `contract` output change `contract_version = 1` to `contract_version = 2`. Then:

```bash
terraform apply -auto-approve
cd consumer
terraform plan
cd ..
```

✅ **You should see:** in the consumer: `Resource precondition failed` with `Unsupported platform contract version. This stack expects version 1.`

**What just happened?** The consumer failed **early and clearly**, instead of misbehaving later. That is what a versioned contract plus a precondition gives you. Change the value back to 1 and re-apply when you are done.

#### A4. Watch the lock

In terminal one:

```bash
terraform apply -auto-approve -var hold_seconds=30
```

In terminal two (same folder), while it runs:

```bash
terraform plan
```

✅ **You should see:** `Error acquiring the state lock` with a `Lock Info` block (ID, Operation, Who, Created).

Now try the polite version in terminal two:

```bash
terraform plan -lock-timeout=60s
```

✅ **You should see:** `Acquiring state lock. This may take a few moments...` and then it continues once terminal one finishes.

**What just happened?** The local backend also locks, using a file next to the state. GCS does the same with a `.tflock` object. `-lock-timeout` turns "fail now" into "wait in line".

### Part B: GCS (optional, a few cents)

You need a **sandbox** GCP project and `gcloud auth application-default login` done. Pick a globally unique bucket name.

#### B1. Create the state bucket

```bash
cd bootstrap
terraform init
terraform apply -var project_id=YOUR_PROJECT -var bucket_name=YOUR_PROJECT-tfstate
cd ..
```

✅ **You should see:** `Apply complete! Resources: 1 added` (more if you passed `state_writers`) and an output `bucket_name`.

Check the settings:

```bash
gcloud storage buckets describe gs://YOUR_PROJECT-tfstate \
  --format="yaml(versioning,soft_delete_policy,uniform_bucket_level_access,public_access_prevention)"
```

✅ **You should see:** versioning enabled, a soft delete duration of 604800 seconds, uniform access true, and public access prevention enforced.

#### B2. Migrate the producer's state into GCS

```bash
cp backend.tf.example backend.tf
terraform init -migrate-state \
  -backend-config="bucket=YOUR_PROJECT-tfstate" \
  -backend-config="prefix=tutorial/03/platform"
```

Answer `yes` to copy state.

✅ **You should see:** `Successfully configured the backend "gcs"!` and a note that state was copied.

```bash
terraform plan
gcloud storage ls gs://YOUR_PROJECT-tfstate/tutorial/03/platform/
```

✅ **You should see:** `No changes.` and an object `default.tfstate`.

**What just happened?** The state moved from the local file into the bucket. The local file is now empty or a stub. From now on, every run reads and writes the bucket.

#### B3. See the lock object

In terminal one:

```bash
terraform apply -auto-approve -var hold_seconds=40
```

In terminal two:

```bash
gcloud storage ls gs://YOUR_PROJECT-tfstate/tutorial/03/platform/
```

✅ **You should see:** both `default.tfstate` **and** `default.tflock` while the apply is running. After it ends, the lock is gone.

#### B4. Version history and restore

```bash
gcloud storage ls -a gs://YOUR_PROJECT-tfstate/tutorial/03/platform/default.tfstate
```

✅ **You should see:** several lines, each ending with `#<generation>`. These are the saved versions.

To restore an older version (practice only, do not run on something important):

```bash
gcloud storage cp \
  "gs://YOUR_PROJECT-tfstate/tutorial/03/platform/default.tfstate#GENERATION" \
  gs://YOUR_PROJECT-tfstate/tutorial/03/platform/default.tfstate
terraform plan
```

✅ **You should see:** `terraform plan` works. If you restored an older state it may show differences. That is expected: you restored an older memory.

---

## 🧹 Clean up

Part A:

```bash
cd consumer && terraform destroy -auto-approve && cd ..
terraform destroy -auto-approve
rm -f backend.tf
rm -rf .terraform .terraform.lock.hcl terraform.tfstate* consumer/.terraform consumer/.terraform.lock.hcl consumer/terraform.tfstate*
```

Part B (do this **after** destroying the producer so its state is cleaned up):

```bash
# bucket has force_destroy = true by default in this tutorial
cd bootstrap
terraform destroy -var project_id=YOUR_PROJECT -var bucket_name=YOUR_PROJECT-tfstate
rm -rf .terraform .terraform.lock.hcl terraform.tfstate*
```

> If you removed `backend.tf` before destroying the producer, run `terraform init -migrate-state` first or destroy while the backend is still configured. Otherwise Terraform has no state to destroy from.

---

## ⚠️ Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Using a variable in the backend block | `Variables may not be used here` | Partial configuration with `-backend-config` |
| `init -reconfigure` to change bucket | State is not copied, plan wants to create everything | `init -migrate-state` |
| Read-only role for plan identities | Plan fails to create the lock | Give lock permission (objectUser) or `-lock=false` knowingly |
| Bucket without versioning | A bad write is permanent | Enable versioning and soft delete in bootstrap |
| `force-unlock` without checking | Two writers at once | Check CI and the Who field first |
| Granting `roles/editor` on the project for state access | Far too wide | Bucket-level role with prefix condition |
| Downloaded SA key in CI | Long-lived credential | Workload Identity Federation (lesson 18) |
| Consumer reads another team's whole state | Secret exposure and tight coupling | Data lookup or published contract |
| Bootstrap state left only on one laptop | Single point of failure | Back it up or manage it deliberately |

---

## ✅ Check yourself

**1. Why can't you write `bucket = var.state_bucket` in a backend block?**
<details><summary>Answer</summary>Terraform must configure the backend before it evaluates variables, locals or anything else, because loading state comes first. Use partial configuration: omit the values in code and pass them with <code>-backend-config</code> at <code>init</code>.</details>

**2. How does GCS locking work without a database?**
<details><summary>Answer</summary>Terraform creates a <code>.tflock</code> object next to the state with a "create only if absent" condition. Object creation is atomic, so only one run succeeds. The object holds lock info. Terraform deletes it at the end of the run.</details>

**3. You changed the bucket name in the backend block and ran `terraform init -reconfigure`. The plan now wants to create 200 resources. What happened and what do you do?**
<details><summary>Answer</summary><code>-reconfigure</code> switched to the new, empty location without copying state. The real resources exist, so an apply would create duplicates or fail. Do not apply. Point back to the old backend and run <code>init -migrate-state</code> to a new one, or copy the old state object into the new bucket.</details>

**4. Your CI plan job uses a service account with read-only access to the state bucket. Plans fail on locking. What are your options?**
<details><summary>Answer</summary>Plan takes the lock, which needs create and delete on the <code>.tflock</code> object. Either grant that identity <code>roles/storage.objectUser</code> on the state prefix (it still cannot change infrastructure without other roles), or run PR plans with <code>-lock=false</code> accepting that the state may change under it.</details>

**5. (Architect) Team B wants Team A's VPC and subnet IDs. Compare `terraform_remote_state` with a published contract, and choose.**
<details><summary>Answer</summary><code>terraform_remote_state</code> is the simplest but requires B to read A's whole state (secrets included) and couples B to A's internals. A published, versioned contract (a small JSON object or other published config) exposes only what B needs, lets A refactor freely, and avoids granting state access. For different teams choose the contract (or a data lookup by naming convention). Use <code>terraform_remote_state</code> only inside one team where the state holds no secrets.</details>

**6. (Architect) Design the state storage for 40 teams and three environments with compliance requirements.**
<details><summary>Answer</summary>A dedicated tooling project. Separate buckets for production and non-production. Versioning, soft delete, uniform access, public access prevention, CMEK, Data Access audit logs. Prefix layout <code>team/layer/env</code>. Each pipeline identity gets objectUser limited by an IAM condition on its prefix. Humans get no direct access to production state. Bootstrap is code with strict review. Add a quarterly restore drill and alerts on deletion or unusual reads.</details>

---

## 🎤 Interview questions

**Q1. Why remote state, and what does a backend give you beyond storage?**
<details><summary>Answer</summary>Shared access for a team, locking to prevent concurrent writes, durability and versioning, access control and auditing, and in some backends remote execution. Local state cannot be shared safely.</details>

**Q2. How do you handle a stuck state lock?**
<details><summary>Answer</summary>Read the lock info (who, when, operation). Confirm the run is really dead (check CI, ask the person). Then <code>terraform force-unlock LOCK_ID</code>. Never delete the lock object blindly and never use <code>-lock=false</code> to bypass it for writes.</details>

**Q3. How do you manage different environments with the GCS backend when backend blocks cannot use variables?**
<details><summary>Answer</summary>Use partial configuration, passing <code>bucket</code> and <code>prefix</code> via <code>-backend-config</code> per environment, or use a directory per environment with its own backend block. The pipeline passes the right values.</details>

**Q4. What are the risks of `terraform_remote_state`?**
<details><summary>Answer</summary>The reader needs access to the whole state, which can contain secrets. It couples the consumer to the producer's backend location and output names. It reads only root outputs. Alternatives are data sources and published contracts.</details>

**Q5. How do you migrate state from one backend to another safely?**
<details><summary>Answer</summary>Stop other runs, back up with <code>state pull</code>, change the backend block, run <code>init -migrate-state</code>, confirm <code>plan</code> shows no changes, inform the team. Avoid <code>-reconfigure</code> because it does not copy state.</details>

**Q6. How would you recover if someone overwrote the production state object?**
<details><summary>Answer</summary>List object generations with <code>gcloud storage ls -a</code>, copy the last good generation back over the live object, then run <code>plan</code> to verify no unexpected changes. This is why versioning and soft delete are required on the state bucket.</details>

---

## 📚 Official docs

- GCS backend: https://developer.hashicorp.com/terraform/language/backend/gcs
- Backends overview: https://developer.hashicorp.com/terraform/language/backend
- State locking: https://developer.hashicorp.com/terraform/language/state/locking
- `terraform_remote_state`: https://developer.hashicorp.com/terraform/language/state/remote-state-data
- `terraform init` (migrate and reconfigure): https://developer.hashicorp.com/terraform/cli/commands/init
- Google provider, `google_storage_bucket`: https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket
- Cloud Storage object versioning and soft delete: https://cloud.google.com/storage/docs/object-versioning

---

**Previous:** [02 – Advanced state management](../02-advanced-state-management/Readme.md)  |  **Next:** [04 – Environment strategies, workspaces and layouts](../04-environment-strategies-workspaces-and-layouts/Readme.md)
