# Scaling Terraform to Large Codebases  🏗️

> When one team becomes forty teams, one folder and one state file stop working: split by lifecycle and blast radius, connect stacks with clear contracts, and give every stack an owner.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (local and random providers only)

## 🧠 The big idea (real-world analogy)

Think of **a city and its districts**.

A village can have one mayor who decides everything. A city of ten million cannot. It is split into districts. Each district has its own office, its own budget and its own rules. Roads between districts are agreed in writing, so one district can not secretly rebuild a road that another district depends on.

| City world | Terraform world |
| --- | --- |
| A district | A **stack** (one root module with its own state file) |
| The district office | The team that owns the stack |
| Rules about roads between districts | **Contracts**: the outputs a stack promises to keep stable |
| A flood that stays inside one district | A small **blast radius** |
| City planning office | The platform team |
| Zoning laws | Policy as code and CODEOWNERS |

> ⚠️ **Where the analogy breaks:** districts in a city are physical and stay split. Stacks are only a convention. Nothing stops you from putting everything in one state. You must split on purpose, and splitting has a running cost: every connection between stacks is something you now have to keep stable and apply in the right order.

## 🤔 Why does this matter at scale?

Without a split strategy, real teams hit the same walls:

- **A plan takes 25 minutes.** One state file holds 4,000 resources. Every plan asks the cloud about all of them.
- **One typo, huge damage.** A change to a tag in the "everything" state shows 300 changes. Reviewers stop reading. Someone approves a destroy by accident.
- **Teams queue for one lock.** Only one apply can hold a state lock. Forty engineers wait for each other.
- **Nobody owns anything.** A failing apply at 2 a.m. and nobody knows whose it is.
- **Permissions are all or nothing.** To change a bucket, the pipeline needs rights to the whole organisation.
- **Upgrade fear.** Upgrading the provider means testing 4,000 resources at once, so nobody does it.

## ⚡ In one minute

- A **stack** = one root module + one state. It is the unit of apply, lock, permission and blame.
- Split stacks by **how often they change** (lifecycle) and **how bad a mistake would be** (blast radius). Not by cloud product name.
- Stacks talk through **outputs as contracts**: `terraform_remote_state`, data sources, or a shared parameter store.
- Monorepo vs polyrepo is mostly about **ownership and review**, not about Terraform.
- Tools like Terragrunt and Terraform Stacks reduce the copy-paste and ordering work between stacks.
- Speed levers exist (`-parallelism`, `-refresh=false`, `-target`), but **splitting beats tuning**.

## 📖 Words you'll see

| Word | Meaning |
| --- | --- |
| **Stack** | One root module plus its own state. The thing you plan and apply. |
| **Blast radius** | How much can break if a change in this stack goes wrong. |
| **Lifecycle** | How often something changes. A VPC changes yearly; an app config changes daily. |
| **Contract** | The outputs one stack promises to keep stable for others. |
| **Monorepo** | All stacks and modules in one Git repository. |
| **Polyrepo** | One repository per stack, or per team. |
| **Terragrunt** | A thin wrapper around Terraform that removes repeated backend and provider code and orders stacks. |
| **Terraform Stacks** | A HashiCorp feature (HCP Terraform) to describe many linked deployments in one definition. Check the docs for current availability. |
| **CODEOWNERS** | A file in GitHub or GitLab that says who must review changes to which paths. |
| **Platform team** | The team that builds the paved road (modules, pipelines, guardrails) for other teams. |

## 🛠️ Before you start

This module assumes you already know:

- Basic modules, variables and outputs.
- Remote state and locking (module 03) and environment layouts (module 04).
- How to read a plan (module 01).

Cost: **free**. The hands-on uses the `local` backend and `terraform_data`/`random` only. Nothing touches a cloud.

You need Terraform 1.9 or newer.

## 1. Start small: what is a stack?

A stack is a folder you run `terraform apply` in. It has:

1. Its own **state file**.
2. Its own **lock**.
3. Its own **credentials** (ideally).
4. Its own **plan time**.

Four things, one boundary. When someone says "split the state", they mean "make more stacks".

```text
before:                           after:
  infra/                            stacks/
    main.tf  (4,000 resources)        foundation/   (org, projects, network)  rarely changes
    state: one file                   platform/     (GKE, shared services)     monthly
                                      app-shop/     (app resources)            daily
                                      app-billing/                             daily
```

## 2. How to choose the split

Two questions decide almost every cut.

**Question 1: how often does it change?** Put slow things and fast things in different stacks. Fast changes then do not re-plan slow things.

**Question 2: if this goes wrong, how bad is it?** Put things that are scary to break (networks, IAM, databases) away from things that are cheap to break (a test Cloud Run service).

```text
        change often
             ^
             |   [app config]      [feature flags]
             |
             |   [GKE node pools]
             |
             |   [shared network]  [org policies]
  low risk <-+----------------------------------> high risk
             |   [project factory]
         change rarely
```

A good rule of thumb teams use:

| Layer | Examples | Changes | Blast radius |
| --- | --- | --- | --- |
| Foundation | org, folders, projects, shared VPC, state buckets | a few times a year | huge |
| Platform | GKE, shared load balancers, logging, DNS zones | monthly | large |
| Application | services, databases, buckets, IAM for one app | daily | small |

Other good split signals:

- **Different owners**: network team vs app team.
- **Different permissions**: the pipeline for foundation needs org-level rights; the app pipeline should not.
- **Different environments**: prod and dev should never share a state.
- **Different providers or regions**: a regional stack can fail without touching another region.

Bad split signals (anti-patterns):

- "One stack per Terraform resource type" (`all-buckets/`, `all-firewalls/`). Resources that belong together get separated, and every app change needs three stacks.
- "One stack per developer". Drift and duplication follow.
- Splitting too early. A 60-resource project does not need 12 stacks.

## 3. Connecting stacks: contracts

When you split, stacks need to share facts ("the network is called net-x"). There are three common ways.

### 3.1 `terraform_remote_state` (read another stack's outputs)

```hcl
data "terraform_remote_state" "foundation" {
  backend = "local"
  config = {
    path = "../../.lab-state/foundation.tfstate"
  }
}

locals {
  network = data.terraform_remote_state.foundation.outputs.network
}
```

Line by line:

- `data "terraform_remote_state"` reads **only the outputs** of another state.
- `backend` and `config` describe where that state lives (real life: `gcs` with bucket and prefix).
- `.outputs.network` is the output named `network` in the foundation stack.

The catch: the reader needs **read access to the whole state file**, and state can contain secrets (module 09). That is why many large teams avoid it across trust boundaries.

### 3.2 Data sources (ask the cloud, not the state)

```hcl
data "google_compute_network" "shared" {
  name    = "net-prod"
  project = var.host_project_id
}
```

The app stack asks Google directly. It needs only cloud read permission, not access to another team's state. The cost: it relies on **naming conventions** (a name string) rather than a typed output.

### 3.3 A shared parameter store

The foundation stack **publishes** values (for example into Secret Manager or a small config bucket object), and consumers read them. This gives a real, versioned API between teams, but adds one more moving part.

### Which one?

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| `terraform_remote_state` | Typed outputs, easy, no naming tricks | Reader sees the whole state; tight coupling to backend layout | Same team or same trust zone |
| Data source on cloud | Least privilege, no coupling to state | Depends on names or labels; error shows at plan time | Different teams, stable names |
| Parameter store / published config | Explicit versioned contract; works across tools | Extra resource to manage | Many consumers, strict ownership |
| Pass values as variables from the pipeline | Simplest | Manual wiring, easy to go stale | Few values, small setups |

### The rule of contracts

Treat outputs of a shared stack like a public API:

- **Add** outputs freely.
- **Never rename or remove** an output without a deprecation period.
- Prefer **one object output** (`network = { name, cidr }`) over many loose ones. You can add fields without breaking anyone.
- Document each output with a `description`.

## 4. Order of apply across stacks

Stack B reads stack A's output. So A must be applied first. In a laptop world you remember. At scale you need a rule:

- **CI pipelines with explicit ordering** (job B `needs` job A).
- **Terragrunt** `dependency` blocks, which also run `plan` and `apply` in the right order.
- **Terraform Stacks** (HCP Terraform), which understand links between components and deployments.

Plain Terraform has no cross-stack ordering. That is a design choice: a stack is the unit, and the graph stops at the state boundary.

A useful discipline is **one-way dependencies**: foundation <- platform <- app. Never let foundation read from app. If you find a cycle, your split is wrong.

## 5. Monorepo vs polyrepo

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| **Monorepo** (all stacks and modules together) | One place to search; one PR can change a module and its users; shared CI; easy refactors | Needs CODEOWNERS and path-based CI; noisy history; big checkouts | Platform team owns most things; 5 to 200 stacks |
| **Polyrepo** (a repo per stack or team) | Clear ownership; separate permissions; independent release | Module upgrades need many PRs; drift in conventions; harder to search | Autonomous teams; strict access boundaries |
| **Hybrid** (modules in their own repo, stacks in a monorepo) | Modules versioned like products; stacks stay easy to change together | Two places to look; need a release process for modules | Most big organisations end up here |

A very common winning pattern:

- **Module repo(s)**: versioned with Git tags (`v1.4.0`), consumed with `?ref=v1.4.0`.
- **Live repo** (monorepo of stacks): which module version each stack uses is visible in code.

Path-based CI is the key tool in a monorepo. Only run plan for the folders that changed:

```yaml
on:
  pull_request:
    paths: ["stacks/app-shop/**", "modules/**"]
```

Note: if `modules/**` changes, every stack using that module may be affected. A change to a shared module should trigger plans for **all consumers**. This is why module versioning matters (module 05): pin consumers to a tag so a module change does not silently hit 80 stacks at once.

## 6. Reducing repetition: Terragrunt and Stacks

When you have 40 stacks, you repeat the same backend block 40 times, and the same provider block, and the same variables.

**Terragrunt** is a wrapper tool. It reads a small `terragrunt.hcl` per stack and generates the backend and provider code for you.

```hcl
# live/prod/app-shop/terragrunt.hcl   (Terragrunt, not Terraform)
include "root" {
  path = find_in_parent_folders()
}

terraform {
  source = "git::https://example.com/modules.git//cloud-run?ref=v1.4.0"
}

dependency "foundation" {
  config_path = "../../foundation"
}

inputs = {
  network_name = dependency.foundation.outputs.network.name
}
```

What this shows:

- `include` pulls in the shared backend and provider rules from a parent file.
- `source` pins the module version.
- `dependency` gives you the order of apply and a typed output, like remote state but with ordering.
- To run many stacks, Terragrunt has `run --all` (older versions used `run-all`; check the docs for your version).

**Terraform Stacks** (an HCP Terraform feature) solve the same problem inside HashiCorp's platform. You describe **components** (modules) and **deployments** (instances such as `dev`, `prod`) in `.tfcomponent.hcl` and `.tfdeploy.hcl` files. The platform plans them in order. Status and details change, so read the current docs before relying on it.

**OpenTofu** users have Terragrunt too; it works with both.

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| Plain Terraform + CI ordering | Nothing new to learn; fewer tools | Copy-paste of backend and provider blocks; manual order | Under about 15 stacks |
| Terragrunt | DRY configs; dependency order; huge community | One more tool and syntax; version coupling; debugging has two layers | 15+ stacks, self-hosted CI |
| Terraform Stacks (HCP) | First-party; understands multi-deployment | Tied to HCP Terraform; newer; check feature status | You already use HCP Terraform |
| In-house generator (scripts, templates) | Fits your org exactly | You own the maintenance forever | You have a strong platform team and unusual needs |

## 7. Performance: making plans faster

Splitting is the real fix. But know the levers.

### 7.1 What makes a plan slow?

A plan does a **refresh**: for every resource, call the cloud API to read its current state. 4,000 resources = 4,000+ API calls. Rate limits (module 21) make it worse.

### 7.2 The levers

```bash
# default is 10 operations at the same time
terraform plan -parallelism=30

# skip the refresh; trust the state file
terraform plan -refresh=false

# plan only part of the graph (an emergency tool, not a habit)
terraform plan -target=module.app_shop
```

| Lever | What it does | Risk |
| --- | --- | --- |
| `-parallelism=N` | More simultaneous operations | Hits API quotas (429 errors); can make things slower |
| `-refresh=false` | Skips reading the real world | Misses drift; the plan may be wrong |
| `-target` | Limits the graph | Skips dependencies and leaves state inconsistent with code; official docs call it for exceptional use only |
| Split the stack | Smaller graph | Needs contracts and ordering |
| Provider batching and caching | Fewer calls | Provider specific; check provider docs |

A safe pattern: **fast PR plans** with `-refresh=false` for quick feedback, plus a **scheduled full plan** (module 18) that finds drift. Never apply from a no-refresh plan without understanding the risk.

### 7.3 A rough size guide

There is no official number. Many teams feel pain when a state passes **a few hundred to a thousand resources** or when a plan passes **5 to 10 minutes**. Use plan time and review pain as your signal, not a fixed count.

## 8. Ownership and governance

Splitting technically is half the job. The other half is people.

### 8.1 CODEOWNERS

```text
/stacks/foundation/     @example-org/network-team @example-org/platform-team
/stacks/app-shop/       @example-org/shop-team
/modules/               @example-org/platform-team
/policy/                @example-org/security-team
```

With branch protection set to "require review from code owners", **nobody can merge a change to foundation without the network team**. This turns your folder layout into a permission model. The file `CODEOWNERS.example` in this folder has a copy.

### 8.2 The platform team model

A platform team does not do everyone's Terraform. It builds the **paved road**:

- Golden modules (module 05 and 22).
- Pipeline templates (module 18).
- Policy checks (module 17).
- Docs and an "easy button" to create a new stack.

Product teams drive on the road. They can leave it, but then they own the consequences.

| Responsibility | Platform team | Product team |
| --- | --- | --- |
| Org, projects, network | Owns | Requests |
| Module quality and versions | Owns | Uses |
| App infrastructure | Supports | Owns |
| Pipeline template | Owns | Uses |
| On-call for an app stack | No | Yes |

### 8.3 Scoped identities

Each stack (or layer) gets its own **service account** with only the rights it needs. The app pipeline cannot touch the network. This turns a pipeline compromise from "the whole org" into "one app".

## 🏗️ Architect's view

### Trade-offs of splitting more

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| Few big stacks | Easy references; one apply | Slow; scary; lock contention | Small teams, small estate |
| Many small stacks | Fast; low blast radius; clear owners | Contracts, ordering, more pipelines | Many teams; fast-moving apps |
| Split by environment first | Prod isolated from dev | Repeated code (solve with modules) | Always, for prod |
| Split by lifecycle layer | Matches how things change | Needs one-way dependency discipline | Medium to large estates |

### Failure modes and blast radius

- **Cross-stack breaking change.** Someone renames an output. Every consumer fails at plan time. Fix: contract rules, and a CI check that lists consumers.
- **Stale contract.** Consumer reads an old output because the producer was not applied yet. Fix: pipeline ordering.
- **Hidden cycles.** A reads B and B reads A. Fix: one-way layers.
- **Shared module bomb.** One module change fans out to 80 stacks. Fix: version pins and staged rollout (canary stacks first).
- **Orphan stack.** The team left; nobody owns it. Fix: CODEOWNERS plus a quarterly ownership review.

### Limits to know

- A state is a single JSON file. Large states are slow to read, write and lock. GCS object limits are not usually the issue; **plan time** is.
- Cloud API quotas are per project and per minute. 40 parallel pipelines in one project can exhaust them.
- Terragrunt and Stacks add their own limits and versions. Pin them.

### Security

- Remote state reads give access to everything in that state. Prefer outputs through data sources across trust boundaries.
- One service account per layer; no shared "admin" runner.
- CODEOWNERS is a control only if branch protection enforces it.

### Cost

- More stacks means more pipelines and more CI minutes. Path filters save a lot.
- Slow plans cost engineer time, which is usually the biggest cost.

### Anti-patterns

- A "God stack" that holds everything.
- A different mega-tool for every team.
- Cross-stack reads in both directions.
- `-target` as the normal way to apply.
- Copying a stack folder to make a "new env" with edits that are never merged back.

### What big teams do

- A **small number of layers** (foundation, platform, app) and a **stack-per-app-per-environment** inside the app layer.
- A **module registry or tagged Git modules** with a changelog.
- **One generated pipeline per stack** from a template.
- **Scheduled drift detection** per stack with an owner who is paged.
- A **catalogue** (a simple table or Backstage) listing every stack, its owner and its last apply.

## 🧪 Hands-on

You will make two stacks. The first publishes a network contract. The second reads it. Everything is local and free.

Files in this folder:

```text
stacks/
  foundation/main.tf   # the slow stack, publishes output "network"
  app/main.tf          # the fast stack, reads that output
CODEOWNERS.example
```

1. Open a terminal in this folder:

   ```bash
   cd 19-scaling-terraform-large-codebases
   ```

2. Apply the foundation stack:

   ```bash
   cd stacks/foundation
   terraform init
   terraform apply
   ```

   Type `yes` when asked.

   ✅ You should see: `Apply complete! Resources: 2 added` and an output `network = { cidr = "10.20.0.0/16", name = "net-..." }`.

   **What just happened?** Terraform created a random name and a `terraform_data` item. It wrote state to `.lab-state/foundation.tfstate` in this module folder, outside the stack folder.

3. Apply the app stack:

   ```bash
   cd ../app
   terraform init
   terraform apply
   ```

   ✅ You should see: `1 added` and an output `app` whose `attached_to` equals the foundation network name.

   **What just happened?** The app stack read the foundation's **outputs** through `terraform_remote_state`. It never needed to know how the network is built.

4. Break the contract on purpose. Open `stacks/foundation/main.tf`, rename the output `network` to `net`, then:

   ```bash
   cd ../foundation
   terraform apply
   cd ../app
   terraform plan
   ```

   ✅ You should see: an error like `This object does not have an attribute named "network"`.

   **What just happened?** You renamed a public output. The producer applied happily. The consumer broke at plan time. This is exactly the "cross-stack breaking change" above. Rename it back to `network` and re-apply foundation.

5. See why stacks are quick to plan. Compare:

   ```bash
   cd ../app
   time terraform plan
   ```

   The app stack only knows about one resource, so it is quick regardless of how big foundation grows.

6. Try the speed levers (no real effect here, just see the syntax):

   ```bash
   terraform plan -refresh=false
   terraform plan -parallelism=2
   ```

   ✅ You should see: `No changes.` in both cases.

## 🧹 Clean up

Destroy in the **reverse** order of apply: consumers first, producers last.

```bash
cd stacks/app
terraform destroy
cd ../foundation
terraform destroy
cd ../..
rm -rf .lab-state stacks/*/.terraform stacks/*/.terraform.lock.hcl
```

If you destroyed foundation first, the app stack could no longer read its outputs. This is the same rule you use in real life.

## ⚠️ Common mistakes

1. **Splitting by resource type** instead of by lifecycle and owner.
2. **Splitting too early.** Start with one stack per environment and split when pain appears.
3. **Reading another stack's whole state across teams** and thereby giving read access to secrets.
4. **Renaming outputs** without telling consumers.
5. **Using `-refresh=false` or `-target` in apply pipelines** as a speed fix.
6. **One service account for all stacks.** A leak means total loss.
7. **CODEOWNERS file with no branch protection.** It is only advice then.
8. **Cyclic dependencies** between stacks.

## ✅ Check yourself

**Q1.** What are the four things a stack gives you?

<details><summary>Answer</summary>
Its own state, lock, credentials and plan time. These make it the unit of apply and blame.
</details>

**Q2.** Why is splitting by lifecycle better than splitting by resource type?

<details><summary>Answer</summary>
Resources that change together belong together. Splitting by type means one feature touches many stacks, and fast and slow things still share plans.
</details>

**Q3.** Name two ways to share data between stacks and one downside of each.

<details><summary>Answer</summary>
`terraform_remote_state`: the reader can see the whole state, which may hold secrets. Data source: relies on names or labels staying the same and is less typed.
</details>

**Q4.** Why is `-target` not a performance fix?

<details><summary>Answer</summary>
It skips parts of the graph, so state and config can disagree. It is for emergencies. The real fix is a smaller stack.
</details>

**Q5 (architect).** Your organisation has 60 stacks and 12 teams. A shared module change affected 30 stacks at once and caused an incident. What do you change?

<details><summary>Answer</summary>
Version the module and pin consumers to tags. Roll out new versions to a few low-risk stacks first, then widen. Add CI that lists consumers of a changed module and plans them. Give the module a changelog and an owner.
</details>

**Q6 (architect).** Design the split for a company with a network team, a platform team and 15 product teams, across dev, staging and prod.

<details><summary>Answer</summary>
Foundation layer (network team, per environment, own pipeline and service account). Platform layer (platform team, per environment). App layer (stack per app per environment, owned by product teams). One-way dependencies. Contracts through outputs or data sources. CODEOWNERS per path. Prod has its own state and credentials, separate from non-prod.
</details>

## 🎤 Interview questions

<details><summary>How do you decide when to split a Terraform state?</summary>
When plan time or review size hurts, when different teams own parts, when permissions differ, or when blast radius is too high. I split along lifecycle and ownership.
</details>

<details><summary>Monorepo or polyrepo for Terraform?</summary>
Depends on ownership. A monorepo with CODEOWNERS and path-based CI works for most platform-led orgs. Modules often live in their own versioned repos. Pure polyrepo suits autonomous teams with strong boundaries.
</details>

<details><summary>What is the downside of terraform_remote_state?</summary>
The reader needs access to the full state, tight coupling to backend layout, and no ordering. Data sources or a published contract are safer across trust boundaries.
</details>

<details><summary>What does Terragrunt give you?</summary>
DRY backend and provider config, dependency blocks with ordering, and the ability to run many stacks. The cost is another tool and layer to debug.
</details>

<details><summary>How would you speed up a 20-minute plan?</summary>
First split the state. Then consider parallelism within quota, no-refresh plans for PR feedback combined with a scheduled full plan, and provider-level improvements. Avoid `-target` as a habit.
</details>

<details><summary>How do you stop one team breaking another's stack?</summary>
Output contracts, CODEOWNERS, separate service accounts per stack, and versioned modules.
</details>

## 📚 Official docs

- [terraform_remote_state data source](https://developer.hashicorp.com/terraform/language/state/remote-state-data)
- [Resource targeting](https://developer.hashicorp.com/terraform/cli/commands/plan#resource-targeting)
- [Terraform Stacks (HCP Terraform)](https://developer.hashicorp.com/terraform/language/stacks)
- [Terragrunt docs](https://terragrunt.gruntwork.io/docs/)
- [GitHub CODEOWNERS](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners)

**Previous:** [18-cicd-and-drift-detection](../18-cicd-and-drift-detection/Readme.md)  |  **Next:** [20-refactoring-and-upgrading-safely](../20-refactoring-and-upgrading-safely/Readme.md)
