# Best Practices and Project Structure  🏗️

You know how Terraform works. This module is about **habits**: how to lay out folders, name things, pin versions, label resources, catch drift, and avoid the traps that hurt beginners and teams alike.

## 🧠 The big idea (real-world analogy)

Think of **a well-organised kitchen**.

A messy kitchen still makes food, but it is slow, dangerous and nobody else can cook there. A tidy kitchen has labelled shelves, one place for each tool, and a written recipe for everything.

| Kitchen | Terraform |
| --- | --- |
| Labelled shelves | Standard file names (`main.tf`, `variables.tf`, `outputs.tf`) |
| Separate stations for baking and grilling | Separate folders per environment (`dev`, `prod`) |
| Shared tools in one drawer | Reusable modules in `modules/` |
| Recipe says "200 g flour", not "some" | Pinned provider and Terraform versions |
| Name tags on every container | Labels on every cloud resource |
| Someone moved the salt without telling you | **Drift**: the cloud changed outside Terraform |

> ⚠️ **Where the analogy breaks:** in a kitchen, a misplaced tool only annoys you. In Terraform, a wrong folder or a shared state file can delete a production database.

## 🤔 Why do we need this?

Without conventions:

- Nobody can find where a resource is defined.
- Dev and prod share one state, so a dev experiment can destroy prod.
- A new provider version arrives and breaks the build overnight.
- Nobody knows who owns a resource or what it costs.
- Someone clicks in the console, and Terraform later "fixes" it back and surprises everyone.

## ⚡ In one minute

- One folder per environment, shared code in `modules/`.
- One state per environment (separate backend path or bucket prefix).
- Standard file names. Every variable and output has a `description`.
- Pin Terraform and provider versions. **Commit** `.terraform.lock.hcl`. **Never commit** state or real values.
- Put a `labels` map on everything and build it in one place.
- Run `terraform plan` regularly to detect drift.
- Prefer small, boring, readable code over clever code.

## 🧱 What you will build

A small, real layout you can validate on your laptop (no cloud needed):

```
example-layout/
├── modules/
│   └── network/            reusable piece: variables, main, outputs, versions
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       └── versions.tf
└── envs/
    ├── dev/                one folder = one state = one environment
    │   ├── main.tf         calls the module, defines common_labels
    │   ├── variables.tf
    │   ├── outputs.tf
    │   └── versions.tf
    └── prod/               same shape, different values
```

**Time: 30 min | Cost: free (local only)**

## 📖 Words you'll see

- **Convention**: an agreed habit so everyone writes things the same way.
- **Pinning**: fixing a version so it cannot change by surprise.
- **Lock file** (`.terraform.lock.hcl`): records the exact provider versions and checksums you used.
- **Label**: a key/value tag on a cloud resource (GCP calls them *labels*; AWS calls them *tags*).
- **Drift**: the real cloud no longer matches your code or state.
- **Blast radius**: how much can break if one thing goes wrong.

## 🛠️ Before you start

- Terraform installed. This module needs no cloud login. Cost: **free**.

## 🗂️ Practice 1: folder layout

Recommended starter layout for a real project:

```
infra/
├── modules/                 reusable building blocks
│   ├── network/
│   ├── compute/
│   └── storage/
└── envs/
    ├── dev/
    │   ├── main.tf          calls modules
    │   ├── variables.tf
    │   ├── outputs.tf
    │   ├── versions.tf      terraform + provider versions
    │   ├── backend.tf       where this environment's state lives
    │   └── dev.tfvars       non-secret values for dev
    └── prod/
```

Why this works:

- **Each environment folder has its own state.** Mistakes in `dev` cannot touch `prod`. That is a small blast radius.
- **Modules hold the logic once.** Environments only pass different values.
- Folders per environment are easier to read than workspaces (module 15) for most teams, because you can see the differences in code.

Standard file names inside a folder:

| File | What goes in it |
| --- | --- |
| `versions.tf` | `terraform {}` block, required version, providers |
| `backend.tf` | `backend "gcs"` block |
| `variables.tf` | all `variable` blocks |
| `main.tf` | resources and module calls |
| `outputs.tf` | all `output` blocks |
| `locals.tf` | `locals` (optional, for bigger projects) |

Split `main.tf` into `network.tf`, `compute.tf` and so on when it grows past a few hundred lines. Terraform reads all `.tf` files in the folder as one.

## 🔤 Practice 2: naming

- **Resource labels in code** (the second word): use `snake_case` and be descriptive. Use `this` or `main` only when there is exactly one.

  ```hcl
  resource "google_compute_network" "main" { ... }
  ```

- **Do not repeat the type** in the name: `google_compute_network.network` reads badly.
- **Cloud names** follow a pattern: `<app>-<env>-<thing>`, for example `shop-dev-vpc`. Build it once in a local:

  ```hcl
  locals {
    name_prefix = "${var.app}-${var.environment}"
  }
  ```

- Variables and outputs: `snake_case`, and say the unit if it matters (`disk_size_gb`).
- Booleans start with a verb: `enable_logging`.

## 📌 Practice 3: pin versions

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}
```

- `required_version` stops people with a too-old Terraform from running the code.
- `~> 6.0` means "6.x, but not 7.0". You get fixes, not breaking changes.
- Run `terraform init` once and **commit** the generated `.terraform.lock.hcl`. It pins the exact version everyone uses.
- To upgrade on purpose: `terraform init -upgrade`, review, test, commit the new lock file.
- For modules from the registry also pin `version = "..."`. For git sources use `?ref=v1.2.0`.

## 🏷️ Practice 4: labels on everything

Build one map and pass it everywhere:

```hcl
locals {
  environment = "dev"

  common_labels = {
    app         = var.app
    environment = local.environment
    managed_by  = "terraform"
  }
}

module "network" {
  source = "../../modules/network"

  name_prefix = "${var.app}-${local.environment}"
  labels      = local.common_labels
}
```

Line by line:

- `common_labels` is the single source of truth. Change it once and everything follows.
- `managed_by = "terraform"` warns people not to click-edit the resource.
- The module takes a `labels` variable and applies it to its resources.

On GCP, label keys and values must be lowercase letters, digits, dashes or underscores. Many resources accept `labels`; some (like firewall rules) do not. Check each resource's docs.

Add a `provider "google"` `default_labels` block to label most resources automatically:

```hcl
provider "google" {
  project = var.project_id
  default_labels = {
    managed_by = "terraform"
  }
}
```

Labels are what let you answer "who owns this?" and "what does this cost?" in billing reports.

## 🌊 Practice 5: drift

**Drift** means the real world changed without Terraform. Example: someone opens the console and changes a firewall rule.

How to find it:

```bash
terraform plan -refresh-only
```

- `-refresh-only` shows differences between state and reality and changes nothing but the state record (after you approve).
- A normal `terraform plan` also shows drift: it will propose to **undo** the manual change.

What to do:

1. If the manual change was wrong, run `apply` and Terraform puts it back.
2. If the manual change is wanted, copy it into your code, then plan again until it says no changes.
3. Run a scheduled `plan` in CI (for example nightly) and alert on a non-empty result.
4. Make the console read-only for most people. Changes go through code.

## 🪤 Practice 6: gotchas that bite everyone

- **Never edit state by hand.** Use `terraform state` commands (module 12).
- **Never commit** `*.tfstate`, `*.tfstate.backup`, `.terraform/`, or files with real secrets. Do commit `.terraform.lock.hcl`.
- **Do not put secrets in `.tfvars` in git.** Use a secret manager or environment variables (module 18). Remember state can still hold secrets, so protect the bucket.
- **`count` with a list** can destroy the wrong item when you remove from the middle. Prefer `for_each` with stable keys (module 9).
- **Renaming a resource** looks like destroy + create. Use a `moved` block (module 12).
- **Protect important things** with `lifecycle { prevent_destroy = true }` (module 10).
- **One giant state for everything** means every apply is slow and risky. Split by environment and by layer.
- **Always read the plan.** The words `destroy` and `must be replaced` deserve a pause.
- **Avoid `-target`** except for emergencies. It skips dependencies and leaves state half-updated.
- **Do not hardcode** project ids, regions or ids. Use variables and data sources.
- **Format and validate in CI** (modules 24 and 25).
- **Keep modules small and focused.** A module that has 40 variables is hard to use.

## 🧪 Hands-on

1. Open the example.

   ```bash
   cd terraform-tutorial/26-best-practices-and-project-structure/example-layout/envs/dev
   ls ../../modules/network
   ```

   ✅ You should see: `main.tf outputs.tf variables.tf versions.tf`.

2. Initialise and validate.

   ```bash
   terraform init -backend=false
   terraform validate
   terraform fmt -check -recursive ../..
   ```

   ✅ You should see: `Success! The configuration is valid.` and no output from `fmt`.

3. Plan.

   ```bash
   terraform plan
   ```

   ✅ You should see: `Plan: 1 to add, 0 to change, 0 to destroy.` and `network_name = (known after apply)`.

   **What just happened?** The `dev` folder called the shared `network` module and passed a name prefix and labels. The module made one placeholder object (`terraform_data`). The same module could be called from `prod` with different values, with its own separate state.

4. Compare environments.

   ```bash
   diff ../dev/main.tf ../prod/main.tf
   ```

   ✅ You should see: the only difference is `environment = "dev"` versus `"prod"`.

5. Try the habit: break the label rule. In `envs/dev/main.tf` remove `managed_by` from `common_labels`, run `terraform plan`, then put it back. Notice how the single local controls every label.

## 🧹 Clean up

Nothing real was created (the plan was never applied). Remove the downloaded files:

```bash
rm -rf .terraform .terraform.lock.hcl
```

Your own `.gitignore` for a real project:

```
.terraform/
*.tfstate
*.tfstate.*
crash.log
*.auto.tfvars
secrets.tfvars
```

## ⚠️ Common mistakes

- **One state for dev and prod.** One typo can destroy production.
- **Not committing the lock file.** Teammates and CI use different provider versions.
- **Unpinned providers (`version` missing).** A major upgrade breaks you overnight.
- **No descriptions on variables.** Nobody knows what to pass.
- **Hardcoded project id or region.** The code cannot be reused.
- **Fixing drift by clicking in the console again.** It starts a loop. Fix the code.
- **Copy-pasting whole environments** instead of using modules. Bugs get fixed in one copy only.

## ✅ Check yourself

1. Why keep a separate state per environment?
2. What does `version = "~> 6.0"` allow?
3. Should `.terraform.lock.hcl` be committed? What about `terraform.tfstate`?
4. What is drift, and which command shows it without proposing changes to your code?
5. Why prefer `for_each` over `count` for a list of named things?
6. Why label every resource?

<details>
<summary>Answers</summary>

1. It keeps the blast radius small. A mistake or a lock in one environment cannot affect another.
2. Any 6.x version (6.1, 6.50 ...) but not 7.0.
3. Commit the lock file. Never commit state files.
4. Drift is the real cloud differing from your code or state. `terraform plan -refresh-only` shows it.
5. With `for_each` each item has a stable key, so removing one item does not shift and recreate the others.
6. Labels show owner, environment and cost in billing and make clean-up and audits easy.

</details>

## 📚 Official docs

- [Style conventions](https://developer.hashicorp.com/terraform/language/style)
- [Version constraints](https://developer.hashicorp.com/terraform/language/expressions/version-constraints)
- [Dependency lock file](https://developer.hashicorp.com/terraform/language/files/dependency-lock)
- [Standard module structure](https://developer.hashicorp.com/terraform/language/modules/develop/structure)
- [Detect and manage drift](https://developer.hashicorp.com/terraform/tutorials/state/resource-drift)
- [google provider: default_labels](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/provider_reference)

**Next:** [27 – Capstone: three-tier app on GCP](../27-capstone-three-tier-on-gcp/Readme.md)
