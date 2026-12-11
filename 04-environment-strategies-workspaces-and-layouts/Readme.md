# Environment Strategies: Workspaces, Layouts and Promotion  🏗️

> Dev, staging and prod should be the same recipe with different amounts. This lesson compares the four ways to organise that, and tells you when each one breaks.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (local only)

---

## 🧠 The big idea (real-world analogy)

Think of a **restaurant chain**.

- Every branch uses the **same recipe book** (code).
- Each branch has its **own kitchen, own stock and own till** (state, credentials, cloud project).
- Head office decides when a new recipe reaches the branches: first the test kitchen, then one pilot branch, then everywhere (**promotion**).
- A small branch has one oven; the flagship has six. The recipe is the same, the **numbers** differ.

Now picture the alternatives:

- **One kitchen, labelled shelves** (workspaces): cheap, but the cook can grab the wrong shelf, and a power cut hits every "branch".
- **Each branch writes its own recipe book** (copy and paste): everyone drifts apart.
- **Branches of the recipe book per restaurant** (git branch per environment): the books disagree and merging them is painful.

| Analogy | Terraform term |
|---|---|
| Recipe book | Module and root config code |
| Separate kitchens | Separate state, backend and credentials per environment |
| Labelled shelves in one kitchen | CLI workspaces |
| "Promote the recipe" | Bump a module version through dev, staging, prod |
| Oven count per branch | Per-environment input values |
| Branches disagree | **Environment drift** |

> 💡 **Where the analogy breaks:** in a real chain a bad recipe makes one dish wrong. In Terraform a bad change applied to the shared kitchen can delete the whole branch's infrastructure in seconds.

---

## 🤔 Why does this matter at scale?

What goes wrong in real teams:

- Someone runs `terraform apply` thinking they are in `dev`, but the selected workspace was `prod`. The prompt looked identical.
- Staging has been "slightly different" from prod for two years. A change passes staging and breaks prod because of a setting nobody remembers.
- Dev and prod share one service account and one state bucket. A leaked dev credential can touch prod.
- A hotfix is merged into the `prod` branch only and never back to `main`. Six months later nobody knows what prod really runs.
- The team copies 30 environment folders. A security fix needs 30 identical edits and three are missed.
- Over-clever wrapper layers make it impossible for a new engineer to answer "what does prod actually look like?"

The goal of an environment strategy is: **the same code, small and visible differences, hard walls between environments, and a safe path for changes to travel.**

---

## ⚡ In one minute

- **CLI workspaces** = several states from one configuration and one backend. Good for **identical, short-lived copies** (feature or PR environments). **Weak** for dev versus prod.
- **Directory per environment** = each environment is its own root config with its own backend. Clear and safe. Some repetition. Most common for serious work.
- **Branch per environment** = avoid.
- **Wrapper tools** (Terragrunt style, Terraform Stacks, HCP Terraform workspaces) reduce repetition. They add a layer to learn.
- Keep logic in **versioned modules**. Keep each environment's root as **thin glue**: module call plus inputs.
- **Promotion** = move a module version number (or commit) through the environments in order.
- Fight drift between environments with **small diffs, one module version per environment visible in one place, and automated checks**.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **CLI workspace** | A named state inside one backend. `terraform workspace new dev`. |
| **HCP Terraform workspace** | A different thing with the same name: a whole managed unit (state + variables + runs) in HashiCorp's service. |
| **Root module** | The folder you run `terraform` in. |
| **Environment** | One independent copy of your system: dev, staging, prod. |
| **Promotion** | Moving a tested change to the next environment. |
| **Environment drift** | Environments that were meant to match and no longer do. |
| **DRY** | "Don't repeat yourself". Write each thing once. |
| **Live repo / modules repo** | Split of "what runs where" and "reusable building blocks". |
| **Wrapper** | A tool or pattern that generates or includes root configs (Terragrunt is the best known). |

---

## 🛠️ Before you start

This lesson **assumes you already know**:

- Variables, `locals`, `count`, `lookup` and module calls.
- `terraform workspace new/select/list` exists and what `terraform.workspace` returns.
- The basics of a backend and state (lessons 02 and 03).

**Cost:** free. Everything is local files with the `local` provider.

The folder contains:

| Path | What it is |
|---|---|
| `workspace-demo/` | One config that behaves differently per workspace. |
| `layout-demo/modules/app/` | A small shared module (the "recipe"). |
| `layout-demo/envs/dev/` and `envs/prod/` | Two thin roots that call the module with different numbers. |
| `terragrunt.hcl.example` | What a wrapper-style layout looks like (commented). |

---

## 1. Strategy A: CLI workspaces

### How they work inside

A workspace is **just a different state file** for the same configuration.

- Local backend: `terraform.tfstate.d/<workspace>/terraform.tfstate`.
- GCS backend: `<prefix>/<workspace>.tfstate`.
- The currently selected workspace is remembered in `.terraform/environment` on your machine.
- Code reads it as `terraform.workspace`. The default workspace is called `default` and cannot be deleted.

```bash
terraform workspace list
terraform workspace new dev
terraform workspace select prod
terraform workspace show
```

### Using it in code

```hcl
locals {
  settings = {
    default = { replicas = 1, size = "small" }
    dev     = { replicas = 1, size = "small" }
    prod    = { replicas = 3, size = "large" }
  }

  cfg = local.settings[terraform.workspace]
}
```

Line by line:

- `settings` is a map keyed by workspace name.
- `local.settings[terraform.workspace]` **looks up** the current workspace. If the name is not in the map, Terraform raises an error. That is good. (The old habit `lookup(map, key, "small")` quietly invents a value for typos like `prdo`. Avoid silent defaults for environments.)

### What workspaces are good at

- **Many identical copies**: a preview environment per pull request. `workspace new pr-1234`, apply, test, destroy.
- Quick experiments of the same code.

### What workspaces are bad at

| Problem | Why |
|---|---|
| **Hidden selection** | The selected workspace is invisible in your prompt and in the code you read. Applying to the wrong one is easy. |
| **Same backend and same credentials** | If you can reach dev you can reach prod. No hard wall. |
| **Same code and same provider config** | You cannot give prod a different project or provider settings without `terraform.workspace` conditionals everywhere. |
| **Code reads like a puzzle** | `terraform.workspace == "prod" ? ... : ...` scattered around hides what prod really looks like. |
| **Shared blast radius** | One bucket, one backend config, one permission set for all environments. |
| **Hard to review** | A PR shows one folder. Which environment does it affect? All of them. |

The official docs say CLI workspaces are **not** a suitable way to separate environments that need different credentials or access controls. Take that seriously.

---

## 2. Strategy B: directory per environment

Each environment has its own **root folder**, its own **backend**, its own **state** and, ideally, its own **credentials**.

```
infra/
├── modules/
│   └── app/            # the recipe, written once
│       └── main.tf
└── envs/
    ├── dev/
    │   └── main.tf     # backend + module call + dev numbers
    ├── staging/
    │   └── main.tf
    └── prod/
        └── main.tf
```

A root looks like this (from `layout-demo/envs/prod/main.tf`):

```hcl
module "app" {
  source = "../../modules/app"

  env      = "prod"
  replicas = 3
  size     = "large"
  out_dir  = "${path.module}/out"
}
```

The only things that differ between `dev` and `prod` are the **inputs** and the **backend**. Both are visible by opening two small files side by side:

```bash
diff envs/dev/main.tf envs/prod/main.tf
```

### Pros and cons

| Pros | Cons |
|---|---|
| Hard wall: different backend, different credentials, different project | Some repetition (the module call and provider block) |
| `plan` runs in the folder you are standing in. No hidden selector | Adding an environment means copying a folder |
| PRs show exactly which environment changes | Keeping the folders aligned needs discipline |
| Different environments can run **different module versions** (that is promotion) | |

### How to do inputs per environment

Two common styles:

1. **Inline in the module call** (as above). Best for few values. Visible in review.
2. **A variable file per environment** passed with `-var-file`. For example `terraform plan -var-file=prod.env.tfvars`. Useful when the inputs are many. Remember a hook in this repo blocks creating `*.tfvars` files, so this tutorial uses inline values. Whatever the file name, keep one per environment **next to its root**, never one giant shared file.

Either way, **put all differences in one obvious place**. If someone asks "what differs in prod?" the answer should be one file.

---

## 3. Strategy C: branch per environment

Idea: branch `dev`, branch `staging`, branch `prod`. Merge upward to promote.

It looks tidy. In practice:

- Branches **diverge**: someone fixes prod directly, the fix never returns.
- Merge conflicts in infrastructure code are scary.
- You cannot see "what is different about prod" without a git diff of branches.
- Hotfixes, reverts and cherry-picks create a different history per branch.
- The pipeline has to guess which state goes with which branch.

**Verdict:** avoid for infrastructure. Use **one main branch**, and promote with **versions** (tags) of modules, or with an ordered pipeline over directories.

---

## 4. Strategy D: wrappers (Terragrunt style) and Stacks

If you have 15 environments times 8 components, the "thin root" files add up. Wrapper tools generate or include them.

### Terragrunt style

A small `terragrunt.hcl` per environment, plus one root file that holds the backend once:

```hcl
# live/prod/app/terragrunt.hcl
include "root" {
  path = find_in_parent_folders()
}

terraform {
  source = "git::https://example.com/acme/tf-modules.git//app?ref=v1.4.0"
}

inputs = {
  env      = "prod"
  replicas = 3
  size     = "large"
}
```

What you gain: DRY backend and provider config, dependency ordering between stacks (`dependency` blocks), run-all across folders.
What it costs: another tool and language to learn, another thing to upgrade, a layer between you and plain Terraform (debugging "what did it generate?").

### Terraform Stacks

HCP Terraform offers **Stacks**: a way to describe several configurations (components) and deploy them to several environments (deployments) from one definition, with orchestration between them. It is a HashiCorp-service feature that has been moving from beta toward general availability. **Check the current HCP Terraform docs for its status and limits** before you plan around it.

### OpenTofu note

OpenTofu (the open-source fork) works with the same directory layouts. It has its own additions, such as built-in **state encryption**, and a slightly different set of features in some areas. If you use it, `tofu` replaces `terraform` in every command here. Lesson 20 compares them.

### When a wrapper is worth it

| Situation | Plain Terraform dirs | Wrapper |
|---|---|---|
| 3 environments, 5 components | Fine | Overkill |
| 10+ environments, many components, same shape | Repetitive | Helpful |
| Need cross-stack ordering and `run-all` | Manual scripts | Built in |
| Team is new to Terraform | Simple | Extra layer to learn |

> Start with plain directories. Add a wrapper when copy-paste pain is **measured**, not imagined.

---

## 5. Promotion: how a change travels

A change should reach environments in order, and the **same artifact** should go through all of them.

The artifact is the **module version**:

```hcl
# envs/dev/main.tf
module "app" {
  source = "git::https://example.com/acme/tf-modules.git//app?ref=v1.5.0"   # trying the new one
  ...
}

# envs/prod/main.tf
module "app" {
  source = "git::https://example.com/acme/tf-modules.git//app?ref=v1.4.0"   # still the old one
  ...
}
```

Flow:

1. Merge a module change and tag `v1.5.0`.
2. A PR bumps `dev` to `v1.5.0`. Plan, review, apply.
3. Soak (a day, or a test suite passes).
4. A PR bumps `staging`. Plan, review, apply.
5. A PR bumps `prod`. Plan, review, approval, apply.

A tiny script or a dashboard can list "which version is each environment on", which is your **drift-between-environments** early warning.

Two promotion styles:

| Style | How | Pros | Cons |
|---|---|---|---|
| **Version bump per env** | Pin tags in each root | Explicit, auditable, can hold prod back | More PRs |
| **Same commit, pipeline order** | One repo commit goes dev → staging → prod through the pipeline | Fewer PRs, strict "same code" | Everything moves together, harder to hold one env back |

Pick one and make it boring.

---

## 6. Fighting drift between environments

**Environment drift** is when dev, staging and prod stop being alike. It is different from the drift in lesson 02 (real world versus state). Causes and cures:

| Cause | Cure |
|---|---|
| Hand-edits in the cloud console | Scheduled drift plans (lesson 18), restrict console write access |
| Copied folders edited separately | Put logic in modules; keep roots thin; CODEOWNERS on roots |
| Hotfix applied to prod only | Hotfix goes through the same pipeline and merges back the same day |
| "Temporary" env-specific `if` in the module | Replace with an **input variable** with a documented default |
| Different module versions forgotten | A script or CI check that prints the version for each environment and flags a gap larger than N releases |
| Missing parity of non-functional settings (logging, backups) | Make those **required** module inputs without defaults, so no environment can skip them |

### What should differ, and what should not

| Should differ (inputs) | Should not differ (logic) |
|---|---|
| Sizes, counts, machine types | The shape of the infrastructure |
| CIDR ranges, domain names | Security controls (encryption, private networking) |
| Alert thresholds, retention days (within policy) | Naming conventions |
| Project IDs, service accounts | Which resources exist (except where truly optional) |

If the **logic** has to differ, add a **feature flag variable** (`enable_read_replica = true`) in the module, not an `if env == "prod"`. Then the difference is visible as data in the root.

> 🧠 Aim for "boring parity": prod is dev with bigger numbers and stricter inputs.

---

## 7. DRY versus clarity

Engineers love removing repetition. Infrastructure punishes over-cleverness.

| Style | Looks like | Risk |
|---|---|---|
| **Some repetition** (three small roots) | You can read any root top to bottom | Needs edits in several files for a wide change |
| **Heavy abstraction** (generators, nested includes, dynamic everything) | Almost no repeated lines | Nobody can answer "what is deployed in prod?" without running the tool |

A good test: could a new teammate, on their first day, open one folder and correctly explain what it creates? If not, you may have gone too DRY.

Rule: **repeat configuration (inputs and wiring), never repeat logic (modules).**

---

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| CLI workspaces | Zero duplication, quick copies | Hidden selector, shared backend and creds, hard to review | Short-lived identical copies (PR previews, ephemeral test envs) |
| Directory per environment | Hard walls, readable, plan where you stand | Some repetition | Default for dev/staging/prod |
| Directory per env + environment per project/account | Strongest isolation and blast radius control | More setup (lesson 11) | Anything with real data |
| Branch per environment | Familiar to application teams | Divergence, painful merges | Avoid |
| Terragrunt style wrapper | DRY, ordering, run-all | Extra tool, debugging layer | Many environments with the same shape |
| Terraform Stacks (HCP) | Native multi-environment orchestration | Service-specific, check maturity | You already use HCP Terraform and want that model |
| HCP Terraform workspaces | Managed state, variables, RBAC per workspace | Cost, naming confusion with CLI workspaces | You use HCP Terraform |

### Failure modes and blast radius

| Failure | Blast radius | Prevention |
|---|---|---|
| Apply in wrong workspace | The environment you did not mean | Directories, not workspaces, for prod. Print `terraform.workspace` in the plan header via an output. Pipeline-only apply to prod |
| One credential for all environments | Every environment | Separate service accounts and projects per environment, WIF per pipeline |
| Shared module change breaks all environments at once | All environments using `ref=main` | Pin tags. Never point production at a moving branch |
| Prod falls many versions behind | Security fixes missing, big-bang upgrade later | Automated "version gap" check, regular promotion cadence |
| Mass copy-paste drift | Silent differences | Thin roots, CODEOWNERS, diff tooling |

### Limits

- A CLI workspace shares **backend config and provider config** with all its siblings. It cannot hold different provider credentials.
- `terraform.workspace` is a plain string. Nothing validates it except what you write.
- Wrappers add their own version compatibility matrix with Terraform.

### Security

- Production state, credentials and project must be **different** from non-production. This one decision matters more than any layout choice.
- Different CI identities per environment. Dev pipelines cannot assume prod service accounts.
- Approvals required for prod applies (lesson 18).

### Cost

Duplicated environments cost real money. Control with smaller sizes in dev, schedules that shut down non-prod at night, and short-lived preview environments using workspaces (a good use of them) that are **destroyed automatically**.

### Anti-patterns

- `if terraform.workspace == "prod"` sprinkled through resources.
- Using `lookup(map, workspace, default)` so a typo gets a "small" production.
- `ref=main` or no version in module sources used by production.
- One state bucket and one admin service account for all environments.
- A `prod` git branch that differs from `main`.
- A 400-line `locals` block that computes every environment from one big map.

### What big teams do

- **One project (or account) per environment per team**, created by a landing zone (lesson 11).
- **Directory-per-environment roots** that are thin glue over **versioned modules**.
- **Pipelines promote** through environments in order with approvals. Humans do not apply to prod.
- A **platform team** owns the golden modules and tags releases. Product teams own their roots.
- Workspaces only for **ephemeral previews**, named from the PR number, with automatic destroy.

---

## 🧪 Hands-on

Free and local. Work inside this folder (`04-environment-strategies-workspaces-and-layouts`).

### Part A: workspaces

```bash
cd workspace-demo
terraform init
terraform workspace list
terraform apply -auto-approve
```

✅ **You should see:** workspace list `* default`. Apply creates one file under `out/`: `default-server-0.txt`.

Create and use another workspace:

```bash
terraform workspace new prod
terraform apply -auto-approve
ls out
ls terraform.tfstate.d
terraform workspace list
```

✅ **You should see:** three files for prod (`prod-server-0.txt` to `prod-server-2.txt`), a folder `terraform.tfstate.d/prod`, and the list showing `* prod` and `default`.

**What just happened?** Same code, new empty state, different `local.cfg` because `terraform.workspace` is `prod`. The default workspace's state is still the file `terraform.tfstate` in this folder.

#### The typo trap

```bash
terraform workspace new prdo
terraform plan
```

✅ **You should see:** an error such as `Invalid index` / `The given key does not identify an element in this collection value`.

**What just happened?** Because we used `local.settings[local.env]` and not `lookup(..., "small")`, a mistyped name **stops** instead of quietly creating a "small" production. Try replacing the lookup with `lookup(local.settings, local.env, local.settings["dev"])` yourself to see the quiet, dangerous version.

#### The wrong-workspace trap

```bash
terraform workspace select default
terraform plan
```

✅ **You should see:** `No changes.` Then `terraform workspace select prod` and the same command. Both look the same unless you read carefully. Imagine this on real infrastructure with a destroy.

Clean this part:

```bash
terraform workspace select prod
terraform destroy -auto-approve
terraform workspace select default
terraform destroy -auto-approve
terraform workspace delete prod
terraform workspace delete prdo
cd ..
```

### Part B: directory per environment

```bash
cd layout-demo/envs/dev
terraform init
terraform apply -auto-approve
ls out
cd ../prod
terraform init
terraform apply -auto-approve
ls out
cd ../..
```

✅ **You should see:** one file in dev (`dev-server-0.txt`), three in prod (`prod-server-0.txt` ... `prod-server-2.txt`). Each environment folder now has **its own** `terraform.tfstate`.

Compare the two environments:

```bash
diff envs/dev/main.tf envs/prod/main.tf
```

✅ **You should see:** only a few lines differ: `env`, `replicas`, `size`, and the backend prefix in the comment. That is "boring parity".

#### Try a promotion

Add a new input to the shared module, for example a variable `owner` with a default of `"platform"`, and write it into the file content. Run `terraform plan` in `dev` and in `prod`.

✅ **You should see:** both environments want to change, because the local path module is always the **latest code**. With a local path source there is no way to hold prod back.

Now imagine the module lived in git and each root had `?ref=v1.4.0` or `?ref=v1.5.0`. That is why production roots pin tags (see `main.tf` comments in each env).

**What just happened?** A local path is great for development but gives no promotion control. A tag gives you control: bump dev first, prod later.

#### Simulate a hand edit (environment drift)

```bash
echo "edited by hand" > envs/prod/out/prod-server-0.txt
cd envs/prod
terraform plan
cd ../..
```

✅ **You should see:** a plan that wants to restore the content. This is the same idea as lesson 02's drift, found by a scheduled plan.

---

## 🧹 Clean up

```bash
cd layout-demo/envs/dev && terraform destroy -auto-approve && cd ../prod && terraform destroy -auto-approve && cd ../../..
rm -rf workspace-demo/out workspace-demo/.terraform workspace-demo/.terraform.lock.hcl workspace-demo/terraform.tfstate* workspace-demo/terraform.tfstate.d
rm -rf layout-demo/envs/*/out layout-demo/envs/*/.terraform layout-demo/envs/*/.terraform.lock.hcl layout-demo/envs/*/terraform.tfstate*
```

If you added the `owner` variable experiment, revert it.

---

## ⚠️ Common mistakes

| Mistake | Why it hurts | Fix |
|---|---|---|
| Treating workspaces as environments for prod and dev | Shared backend and credentials, easy wrong-target apply | Directories plus separate backends and projects |
| `lookup(map, workspace, default)` for environment settings | A typo gets a default | Index the map directly so unknown names fail |
| Pointing production at `ref=main` | Every merge instantly changes prod | Pin tags |
| Using a local path module source for production | No promotion control | Publish versions (git tag or registry) |
| Per-environment `if` inside modules | Logic diverges invisibly | Feature variable set in the root |
| Giving CI one credential for all environments | One leak is a total leak | One identity per environment |
| Letting prod fall many releases behind | Painful upgrades, missing fixes | Regular promotion cadence and a version-gap check |
| Confusing CLI workspaces with HCP Terraform workspaces | Wrong expectations | They are different things |

---

## ✅ Check yourself

**1. Where is the state file for workspace `staging` stored with the GCS backend, prefix `app`?**
<details><summary>Answer</summary>At <code>app/staging.tfstate</code> in the bucket (and the default workspace at <code>app/default.tfstate</code>).</details>

**2. Name three reasons CLI workspaces are weak for separating dev and prod.**
<details><summary>Answer</summary>They share one backend configuration and credentials (no hard wall), the selected workspace is hidden state so wrong-target applies are easy, and the code needs <code>terraform.workspace</code> conditionals which make the real prod shape hard to read. Reviews and blast radius are also shared.</details>

**3. What is the difference between `local.settings[terraform.workspace]` and `lookup(local.settings, terraform.workspace, "x")`?**
<details><summary>Answer</summary>Direct indexing raises an error for an unknown workspace name. <code>lookup</code> with a default silently returns the default, so a typo can create a production environment with dev-sized settings.</details>

**4. How do you promote a module change from dev to prod safely?**
<details><summary>Answer</summary>Tag a release of the module. Bump the version pin in the dev root and apply, let it soak or pass tests, bump staging, then prod behind an approval. Each environment pins an exact tag so prod can be held back.</details>

**5. (Architect) You inherit 12 environment folders with 90 percent identical code that has drifted. Outline how you would consolidate.**
<details><summary>Answer</summary>Diff all folders to find real differences. Move shared logic into a versioned module, turning real differences into input variables or feature flags. Convert each folder into a thin root that calls the module. Use <code>moved</code> blocks so state is untouched and require plans showing no changes. Migrate one non-prod environment first, then roll forward. Add CODEOWNERS and a CI check for module version gaps. Consider a wrapper only if the thin roots are still too repetitive.</details>

**6. (Architect) When would you accept CLI workspaces in a production-grade setup?**
<details><summary>Answer</summary>For short-lived, identical, non-production copies like PR preview environments, created and destroyed by automation, in a project with limited permissions. Not for the long-lived prod/staging/dev split, which needs separate backends, credentials and projects.</details>

---

## 🎤 Interview questions

**Q1. Workspaces or directories for environments? Why?**
<details><summary>Answer</summary>Directories (one root and backend per environment) for long-lived environments: hard isolation of state and credentials, visible diffs, no hidden selector. Workspaces for ephemeral identical copies.</details>

**Q2. How do you keep environments from drifting apart?**
<details><summary>Answer</summary>Put logic in versioned modules and keep roots thin, make differences data (inputs), pin and display module versions per environment, automate version-gap checks, run scheduled drift plans, restrict console edits, and force hotfixes through the same pipeline.</details>

**Q3. Why avoid a git branch per environment for Terraform?**
<details><summary>Answer</summary>Branches diverge, hotfixes land on one branch only, merges are risky, and nobody can easily see what differs. One main branch with version-pinned promotion is clearer and auditable.</details>

**Q4. What does Terragrunt solve, and what does it cost?**
<details><summary>Answer</summary>It removes repeated backend and provider configuration and orchestrates dependencies between stacks. The cost is another tool and configuration language, an extra layer when debugging, and its own upgrade matrix.</details>

**Q5. How do you give prod different credentials from dev?**
<details><summary>Answer</summary>Separate cloud projects (or accounts), separate state buckets or prefixes with IAM, and separate CI identities (Workload Identity Federation per environment) so the dev pipeline cannot assume prod identities.</details>

**Q6. What is wrong with `terraform.workspace == "prod" ? 3 : 1` inside a module?**
<details><summary>Answer</summary>The module hides a prod-specific rule inside logic, couples it to workspace naming, and makes behaviour hard to test. Pass the value as an input variable from the root so the difference is explicit data.</details>

---

## 📚 Official docs

- CLI workspaces: https://developer.hashicorp.com/terraform/cli/workspaces
- When not to use workspaces: https://developer.hashicorp.com/terraform/cli/workspaces#when-to-use-multiple-workspaces
- Module sources (git refs): https://developer.hashicorp.com/terraform/language/modules/sources
- HCP Terraform Stacks: https://developer.hashicorp.com/terraform/language/stacks
- Terragrunt documentation: https://terragrunt.gruntwork.io/docs/

---

**Previous:** [03 – Remote state backends and locking](../03-remote-state-backends-and-locking/Readme.md)  |  **Next:** [05 – Advanced module design](../05-advanced-module-design/Readme.md)
