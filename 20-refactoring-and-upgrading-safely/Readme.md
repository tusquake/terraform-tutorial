# Refactoring and Upgrading Terraform Safely  🏗️

> Rename, move, upgrade and adopt resources without destroying anything: the plan is your safety net, and `moved`, `removed` and `import` blocks are your tools.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (only `terraform_data`, local state)

## 🧠 The big idea (real-world analogy)

Think of **renovating a house while the family still lives in it**.

You can move the kitchen, rename the rooms and replace the wiring. But if you simply bulldoze and rebuild, the family has no home that night. So you use labelled boxes ("this box goes to the new kitchen"), you change one circuit at a time, and you keep the old fuse box until the new one is proven.

| Renovation | Terraform |
| --- | --- |
| Labelled box "old kitchen, goes to new kitchen" | `moved` block |
| Throwing a box away without burning the furniture | `removed` block (forget, do not destroy) |
| Adding an existing shed to the house plan | `import` block |
| Blueprint inspector | `terraform plan` |
| Replacing wiring one circuit at a time | Upgrading providers one step at a time |
| Photo of the old layout | Backed-up state and a Git tag |

> ⚠️ **Where the analogy breaks:** in a house you can see what was moved. In Terraform the **address in the state file** is the only link between code and the real thing. If code says "new name" and state says "old name", Terraform believes the old one should be deleted and a new one created. Nothing visible warns you except the plan.

## 🤔 Why does this matter at scale?

Without a safe refactor habit:

- A "harmless" rename of a resource shows `1 to destroy, 1 to add`. On a database, that means data loss.
- Someone moves resources into a module, the plan wants to destroy 40 things, and the team gives up and leaves a mess in the root.
- Provider upgrades are put off for two years. Then a jump from v4 to v6 breaks 300 resources at once.
- A brownfield estate (made by hand in the console) never gets under Terraform because import looks too hard.
- A bad upgrade is applied and nobody knows how to go back.

## ⚡ In one minute

- Code address (for example `terraform_data.web_server`) is how Terraform finds a resource in state. **Change the address, change the identity**, unless you say otherwise.
- Say otherwise with a **`moved` block** (rename, move into or out of a module, change `count` to `for_each`).
- Stop managing something without deleting it with a **`removed` block** (`destroy = false`).
- Bring existing things in with **`import` blocks** (they run in plan, are reviewable, and can generate code).
- A good refactor plan shows **0 to add, 0 to change, 0 to destroy** (only "moved").
- Upgrade **one thing at a time**, read the changelog, run a plan, and keep a way back.

## 📖 Words you'll see

| Word | Meaning |
| --- | --- |
| **Address** | The path of a resource in state, for example `module.web.terraform_data.server`. |
| **Refactor** | Change how code is organised without changing what exists. |
| **`moved` block** | Tells Terraform an address changed. Teaches it the history. |
| **`removed` block** | Remove from state, optionally without destroying the real thing. |
| **`import` block** | Declare "this real thing belongs to this address". |
| **Brownfield** | An environment that already exists and was not built with Terraform. |
| **Drift** | Real world differs from code or state. |
| **Breaking change** | A provider or module change that needs your code to change. |
| **OpenTofu** | Open-source fork of Terraform (Linux Foundation). Mostly compatible. |
| **Dependency lock file** | `.terraform.lock.hcl`, which pins exact provider versions. |

## 🛠️ Before you start

This module assumes you know:

- The basics of state and `terraform state mv` (module 02).
- Modules and variables (module 05).
- How the plan reads (module 01).

Cost: **free**. The lab uses `terraform_data` and a local state file. Nothing touches a cloud.

You need Terraform 1.9 or newer.

## 1. The core problem: identity lives in the address

Consider this tiny config:

```hcl
resource "terraform_data" "web_server" {
  input = { role = "web" }
}
```

State remembers: `terraform_data.web_server` -> (real id `abc`).

Now rename it in code:

```hcl
resource "terraform_data" "web" {
  input = { role = "web" }
}
```

Terraform compares code and state:

- In state but not in code: `terraform_data.web_server` -> **destroy**.
- In code but not in state: `terraform_data.web` -> **create**.

Result: `1 to add, 1 to destroy`. For a VM or database in the cloud that is real downtime or data loss. The fix is to tell Terraform that these two addresses are the same thing.

## 2. The `moved` block

```hcl
moved {
  from = terraform_data.web_server
  to   = terraform_data.web
}
```

Line by line:

- `from` is the old address (as it is in state now).
- `to` is the new address (as it is in code now).
- Terraform edits the address in state during the next plan/apply. The real resource is not touched.

A plan then says:

```text
  # terraform_data.web_server has moved to terraform_data.web
    resource "terraform_data" "web" { ... }

Plan: 0 to add, 0 to change, 0 to destroy.
```

### What `moved` can do

| Change | Example |
| --- | --- |
| Rename a resource | `terraform_data.a` -> `terraform_data.b` |
| Move into a module | `terraform_data.web` -> `module.web.terraform_data.server` |
| Move out of a module | reverse |
| Rename a module call | `module.old` -> `module.new` |
| `count` to `for_each` | `terraform_data.x[0]` -> `terraform_data.x["a"]` |
| Single to indexed | `terraform_data.x` -> `terraform_data.x[0]` |

### Rules to remember

- **Keep the `moved` block** in the code for at least one full release cycle. Other copies of your module (other teams, other environments) may not have applied yet.
- You cannot move between different resource types (a `google_compute_instance` cannot "move" to something else). If a type really changes, you need import plus removal, or the provider's own migration notes.
- Chains work: `a -> b` and then `b -> c`. Keep both blocks.
- Moves across **different state files** need `terraform state mv -state-out`, or `removed` plus `import` (see section 5). The `moved` block works inside one state only.
- A module **published for others** should use `moved` blocks so that its users get silent upgrades. This is the main reason module authors must care.

## 3. Moving into modules: the real recipe

A safe refactor into a module has six steps.

1. **Back up state** (`terraform state pull > backup.json`; with a versioned bucket you already have history).
2. **Write the module**. Copy the resource blocks exactly.
3. **Add the module call** in the root and **delete the old resource blocks**.
4. **Add `moved` blocks** from old address to new address, for every resource.
5. **Run `terraform plan`**. The goal is "0 to add, 0 to change, 0 to destroy" plus "has moved" lines.
6. **Apply**. Commit the code. Keep the `moved` blocks.

If the plan shows a destroy, **stop**. A common cause is that you changed an argument while moving (the name, a label). Refactor and change in two separate pull requests. Never mix.

The lab in this folder does exactly this with a tiny example.

## 4. `for_each` and `count` refactors

Switching `count` to `for_each` changes keys from `[0]`, `[1]` to `["orders"]`, `["users"]`. Without `moved`, all instances are recreated.

```hcl
moved {
  from = terraform_data.db[0]
  to   = terraform_data.db["orders"]
}

moved {
  from = terraform_data.db[1]
  to   = terraform_data.db["users"]
}
```

Tip: this is where **stable keys** matter (module 06). If your `for_each` keys come from something that can change (a list position, a name you rename), every rename becomes a replace.

## 5. The `removed` block: forget without destroying

Old way: `terraform state rm`. It is a command, not reviewable, and easy to forget.

New way (Terraform 1.7+):

```hcl
removed {
  from = terraform_data.legacy

  lifecycle {
    destroy = false
  }
}
```

Meaning:

- `from` is the address of the resource block you **deleted from code**.
- `destroy = false` says "stop managing it, leave the real thing alone".
- With `destroy = true` (the default if you omit it), the real thing is deleted when applied.

Use `removed` when:

- Ownership is moving to another stack (you will `import` it there).
- You want to hand a resource to another team.
- You split a large state.

The safe order for moving a resource between stacks is:

1. In stack B, add the resource code and an `import` block. Plan. Check it shows an import with no changes.
2. In stack A, delete the resource code and add a `removed` block with `destroy = false`.
3. Apply B first (it adopts), then A (it forgets). Order matters: if A forgets first, there is a window where nobody manages it; if B never adopts, you have an orphan.

## 6. The `import` block

```hcl
import {
  to = google_storage_bucket.assets
  id = "my-project/my-existing-bucket"
}

resource "google_storage_bucket" "assets" {
  name     = "my-existing-bucket"
  location = "US"
}
```

(The `id` format differs per resource. Check the "Import" section of each resource's registry page.)

- `to` is the address you want in state.
- `id` is what the provider needs to find the real thing.
- It is evaluated during `plan`, so reviewers see it before anything happens.

### Generate the code for you

```bash
terraform plan -generate-config-out=generated.tf
```

Terraform writes a first draft of the `resource` block into `generated.tf`. Treat it as a draft: clean it (remove read-only and default values), and run plan again until it shows "no changes" apart from the import.

### Import many things: `for_each` in import (1.7+)

```hcl
locals {
  buckets = {
    logs   = "company-logs"
    assets = "company-assets"
  }
}

import {
  for_each = local.buckets
  to       = google_storage_bucket.this[each.key]
  id       = "my-project/${each.value}"
}

resource "google_storage_bucket" "this" {
  for_each = local.buckets
  name     = each.value
  location = "US"
}
```

This is how you adopt 200 existing items without 200 blocks.

### Remove the import block afterwards?

After a successful apply the `import` block does nothing more. You can leave it or delete it. Many teams delete it in a follow-up PR to keep code clean.

### Brownfield at scale: a plan

1. **Inventory.** List what exists (gcloud asset inventory, or a tool such as Terraformer or Google's config export; check the current docs for supported tools).
2. **Pick a slice.** One project, or one resource type.
3. **Import into a scratch stack** with generated config.
4. **Clean and modularise** the generated code.
5. **Reach "no changes"** on plan.
6. **Hand over** to the owning stack and turn on drift detection.
7. **Repeat** by slice.

Do not try to import everything at once. Two common traps: generated code includes values that are default or computed (plan keeps showing changes), and some resources do not support import at all (check docs).

## 7. Upgrading Terraform itself

Terraform keeps backward compatibility inside `1.x`, and a state written by a newer version may not be readable by an older one.

The rules:

1. **Pin the version** in code:

   ```hcl
   terraform {
     required_version = ">= 1.9.0, < 2.0.0"
   }
   ```

2. **Everyone and CI use the same version.** A version manager (tfenv, mise, asdf) plus the pin in CI.
3. **Upgrade one minor version at a time** when you are many versions behind, reading the release notes.
4. **Upgrade CI first on a non-prod stack**, then prod.
5. **A state upgraded by a newer version cannot always go back.** Back up before you upgrade.

### Licence and OpenTofu

HashiCorp changed Terraform's licence to the Business Source License (BSL) with 1.6 in 2023. OpenTofu is a community fork under the Linux Foundation that stayed open source.

| Topic | Terraform | OpenTofu |
| --- | --- | --- |
| Licence | BSL 1.1 | MPL 2.0 |
| CLI and language | Reference | Compatible with 1.5.x and diverging gradually |
| Extra features | HCP Terraform, Stacks, Sentinel integrations | State encryption, some language additions (check their release notes) |
| Registry | registry.terraform.io | OpenTofu registry mirrors most providers |
| Migration | | Often a binary swap; check state version and features used |

Switching is a project, not a toggle: check each version-specific feature you rely on, test on a copy of the state, and read the official migration guide.

## 8. Upgrading providers

A provider has a major version (for example `google` 5 -> 6). Majors can **remove or rename arguments**.

### The safe path

1. Read the **upgrade guide** for the major version on the registry page.
2. Look for **deprecation warnings** in today's plan. Fix them before upgrading.
3. Change the constraint on a **dev stack** first.
4. Run `terraform init -upgrade`. This updates `.terraform.lock.hcl`.
5. Run `terraform plan`. Expect changes in plan output. Understand each.
6. Commit code **and** the lock file.
7. Roll out to staging, then prod.

```hcl
required_providers {
  google = {
    source  = "hashicorp/google"
    version = "~> 6.0"
  }
}
```

`~> 6.0` means "any 6.x, not 7". It lets patch and minor updates in, and keeps majors out.

### Lock file discipline

- **Commit** `.terraform.lock.hcl`.
- Add hashes for every platform your team and CI use:

  ```bash
  terraform providers lock -platform=linux_amd64 -platform=darwin_arm64
  ```

- Bumps happen in their own PR so reviewers see the version change.

### Deprecations

A warning today is a failure tomorrow. Make "zero warnings" a goal in CI. Search plan output for `Deprecated`.

## 9. Rollback: what can you really undo?

Terraform has no undo button. You have layered options.

| Layer | How | Limits |
| --- | --- | --- |
| Code | `git revert` and apply | Re-creates resources; data in deleted databases is gone |
| State | Restore an older object version from a versioned bucket | State then disagrees with reality; plan must be reviewed; do it with locks held |
| Cloud | Backups, snapshots, point-in-time recovery | Outside Terraform; must be set up before |
| Binary | Go back to an older Terraform version | Only if state format is still readable |
| Provider | Pin the old version and restore the lock file | Resource schema may already have been upgraded in state |

A good rollback story is mostly **prevention**:

- `prevent_destroy` on data resources (module 07).
- Plan review, with policy checks that block destroys of critical types (module 17).
- Staged rollout (dev -> staging -> prod).
- Backups of data that Terraform controls.

Rolling forward (fixing and re-applying) is usually safer than rolling back.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| `moved` block | Reviewable, versioned, works for module consumers | Must be kept for a while; only one state | Any rename or move inside one state |
| `terraform state mv` | Works across states; immediate | Manual, not in Git, easy to forget in other environments | One-off cross-state moves, with a runbook |
| `removed` + `import` | Cross-stack handover in code | Needs ordering and two PRs | Splitting or merging stacks |
| Destroy and recreate | Simple | Downtime or data loss | Stateless, cheap resources only |
| Big-bang upgrade | One project | Large unknown blast radius | Almost never |
| Stepwise upgrade | Small, reversible steps | Takes calendar time | Always for prod |

### Failure modes and blast radius

- **Hidden replace.** An argument that forces replacement changes during refactor. Look for `# forces replacement` in plan. Ban mixed refactor-plus-change PRs.
- **Other copies not updated.** A shared module renames a resource without `moved`; every consumer wants to destroy it.
- **State and code out of sync after manual `state mv`.** Always plan immediately after.
- **Lock file drift.** CI on a different platform pulls a different provider build.
- **Import of wrong id.** The resource of another environment gets adopted. Verify names and projects in the plan.

### Limits

- `moved` works within one state. It cannot change resource types.
- `import` support differs per resource. Not all can be imported.
- `-generate-config-out` only works with new import blocks and writes a new file; it will not overwrite an existing file.

### Security

- Back up state before refactors. State holds sensitive data (module 09); treat the backup as sensitive.
- Import runs with the pipeline's permissions. Review the id so nobody adopts a resource they should not manage.

### Cost

- Refactoring is cheap if it shows zero changes. A mistaken replace can be very expensive (a database restore, an IP address that changes, a certificate re-issue).
- Delaying upgrades costs more over time: bigger jumps, more breaking changes.

### Anti-patterns

- Renaming "just for tidiness" in the same PR as a feature change.
- Deleting `moved` blocks right after merge.
- Running `terraform state rm` and hoping.
- Upgrading Terraform and three providers in one PR.
- Having no way to know which Terraform version wrote a state.

### What big teams do

- **Refactor PRs are "plan must show no changes" PRs**, enforced by a CI check that fails if the plan has any add or destroy.
- A **deprecation calendar**: provider and Terraform upgrades happen every quarter, owned by the platform team.
- **Canary stacks**: upgrades hit a dev stack, then a non-critical prod stack, then the rest.
- **Module changelogs** with "moved" notes.
- Renovate or Dependabot opens PRs for provider and module updates.

## 🧪 Hands-on

You will create a flat config, then refactor it into a module with new names, and watch Terraform report **no destroy**. Free and local.

Folders:

```text
before/main.tf         # flat layout; state at ../lab.tfstate
after/main.tf          # module + moved blocks; same state file
after/modules/web/main.tf
```

1. Apply the "before" layout:

   ```bash
   cd 20-refactoring-and-upgrading-safely/before
   terraform init
   terraform apply
   ```

   ✅ You should see: `Apply complete! Resources: 3 added`.

   **What just happened?** Terraform created `terraform_data.web_server` and two `terraform_data.db[...]` items and wrote them to `../lab.tfstate`.

2. List what the state holds:

   ```bash
   terraform state list
   ```

   ✅ You should see:

   ```text
   terraform_data.db["orders"]
   terraform_data.db["users"]
   terraform_data.web_server
   ```

3. Now try the **unsafe way** to see the danger. Switch to the "after" layout **without** its moved blocks:

   ```bash
   cd ../after
   terraform init
   ```

   Temporarily comment out both `moved { ... }` blocks in `after/main.tf`, then:

   ```bash
   terraform plan
   ```

   ✅ You should see: `Plan: 3 to add, 0 to change, 3 to destroy.`

   **What just happened?** The addresses changed, so Terraform thinks the old ones disappeared and new ones appeared. This is the "hidden replace" trap. Put the `moved` blocks back.

4. Plan with the `moved` blocks restored:

   ```bash
   terraform plan
   ```

   ✅ You should see lines such as `terraform_data.web_server has moved to module.web.terraform_data.server` and `Plan: 0 to add, 0 to change, 0 to destroy.`

   **What just happened?** The blocks taught Terraform the history. Only state addresses change.

5. Apply it:

   ```bash
   terraform apply
   ```

   ✅ You should see: `Apply complete! Resources: 0 added, 0 changed, 0 destroyed.`

6. Check the new addresses:

   ```bash
   terraform state list
   ```

   ✅ You should see `module.web.terraform_data.server` and `terraform_data.databases["orders"]`.

7. Practice `removed`. In `after/main.tf`, delete the `terraform_data.databases` resource block and the matching `moved` block for `db`. Add:

   ```hcl
   removed {
     from = terraform_data.databases

     lifecycle {
       destroy = false
     }
   }
   ```

   Then:

   ```bash
   terraform plan
   ```

   ✅ You should see that the databases will be **removed from state** (and not destroyed), with `0 to destroy`.

   Apply it, then run `terraform state list`; the databases are gone from the state.

## 🧹 Clean up

Put the `terraform_data.databases` block back if you want the full destroy to include it (otherwise it is already forgotten and nothing remains to destroy for it). Then:

```bash
cd after
terraform destroy
cd ..
rm -rf before/.terraform after/.terraform before/.terraform.lock.hcl after/.terraform.lock.hcl lab.tfstate lab.tfstate.backup
```

## ⚠️ Common mistakes

1. **Refactoring and changing arguments together.** You cannot tell a move from a replace.
2. **Removing `moved` blocks too soon.** Other users of the module still need them.
3. **Using `state rm` without recording it.** Teammates and other environments are not told.
4. **Upgrading everything at once.**
5. **Not committing `.terraform.lock.hcl`.**
6. **Trusting generated import code.** It includes noise.
7. **Importing into the wrong environment** because the id was copy-pasted from dev.
8. **Skipping the plan after a manual state edit.**

## ✅ Check yourself

**Q1.** What does Terraform use to identify a resource between code and state?

<details><summary>Answer</summary>
The resource address, such as `module.web.terraform_data.server`. Change it without a `moved` block and Terraform sees a delete plus a create.
</details>

**Q2.** What plan summary proves a refactor is safe?

<details><summary>Answer</summary>
0 to add, 0 to change, 0 to destroy, with only "has moved" notes.
</details>

**Q3.** What is the difference between `terraform state rm` and a `removed` block?

<details><summary>Answer</summary>
Both forget a resource without destroying it (with `destroy = false`). The block lives in code, is reviewed and applied the same way in every environment. The command is a manual action on one state.
</details>

**Q4.** What does `~> 6.0` allow?

<details><summary>Answer</summary>
Any 6.x version at or above 6.0, but not 7.0.
</details>

**Q5 (architect).** You must move a database resource from stack A to stack B with no downtime. Describe the sequence.

<details><summary>Answer</summary>
Back up both states. In B, add the code and an `import` block, plan until it only shows the import. In A, remove the code and add a `removed` block with `destroy = false`. Apply B (adopt), then A (forget). Run plans in both to confirm clean. Set `prevent_destroy` in B.
</details>

**Q6 (architect).** Your fleet is two major provider versions behind with 80 stacks. What is your plan?

<details><summary>Answer</summary>
Step by one major. Read the upgrade guide, fix deprecations everywhere first, upgrade a dev canary stack, then low-risk prod stacks, then the rest in batches with plan review. Commit lock files, automate with Renovate, and set a regular upgrade cadence so it does not pile up again.
</details>

## 🎤 Interview questions

<details><summary>How do you rename a resource without destroying it?</summary>
Add a `moved` block from the old address to the new one, then check that the plan shows no destroys.
</details>

<details><summary>moved block vs terraform state mv?</summary>
`moved` is declarative, reviewable and works for everyone who uses the code. `state mv` is imperative, one state at a time, and has to be repeated manually.
</details>

<details><summary>How do you adopt existing infrastructure?</summary>
`import` blocks with `for_each` for many items and `-generate-config-out` for first drafts. Clean the code until plan shows no changes. Work in slices.
</details>

<details><summary>How do you upgrade a provider safely?</summary>
Read the upgrade guide, fix deprecations, upgrade a canary stack with `init -upgrade`, review the plan, commit the lock file, and roll out in stages.
</details>

<details><summary>Terraform or OpenTofu?</summary>
Both work for most code. Terraform has HCP Terraform and HashiCorp support; OpenTofu is open source and has features like state encryption. Choose based on licence needs, ecosystem and tooling. Test migration on a state copy.
</details>

<details><summary>How do you roll back a bad apply?</summary>
Prefer to fix forward. Otherwise revert code and apply, or restore a state version plus fix the real world. Data needs backups outside Terraform.
</details>

## 📚 Official docs

- [Refactoring (moved blocks)](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring)
- [The removed block](https://developer.hashicorp.com/terraform/language/block/removed)
- [Import](https://developer.hashicorp.com/terraform/language/import)
- [Generating configuration](https://developer.hashicorp.com/terraform/language/import/generating-configuration)
- [Dependency lock file](https://developer.hashicorp.com/terraform/language/files/dependency-lock)
- [Google provider upgrade guides](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/version_6_upgrade)
- [OpenTofu migration guides](https://opentofu.org/docs/intro/migration/)

**Previous:** [19-scaling-terraform-large-codebases](../19-scaling-terraform-large-codebases/Readme.md)  |  **Next:** [21-operations-debugging-and-recovery](../21-operations-debugging-and-recovery/Readme.md)
