# Best Practices and Architecture Patterns  🏗️

> A short set of design rules (layers, golden modules, naming, versioning, guardrails) that keep a Terraform estate understandable when hundreds of people touch it.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (`terraform_data` only, no cloud)

## 🧠 The big idea (real-world analogy)

Think of **building a city with building codes**.

Early on, anyone can build a shed anywhere. Later, you have power lines under shed foundations and nobody knows who built what. A city fixes this with a few rules: zones (residential, industrial), standard pipe sizes, house numbers, and an office that approves new buildings. The rules are boring. They are also why a city of millions still works.

| City | Terraform |
| --- | --- |
| Zones | Layers: foundation, platform, app |
| Standard pipe sizes | Golden modules |
| House numbers | Naming and labels |
| Building permit office | Pull requests, CODEOWNERS, policy checks |
| Code versions ("2024 electrical code") | Module and provider version policy |
| Demolition rules | `prevent_destroy`, review of destroys |
| City map | A catalogue of stacks and owners |

> ⚠️ **Where the analogy breaks:** a city grows slowly and rules arrive after problems. In Terraform you can put the key rules in on day one for almost no cost. Late is much more expensive, because renaming and moving live resources is risky (module 20).

## 🤔 Why does this matter at scale?

What real teams see without shared patterns:

- Five teams create five different VPC modules. Security fixes are applied five times (or not).
- Resource names like `test2-final-new`. Nobody can tell what is safe to delete.
- No labels, so the bill cannot be split by team.
- A module is edited in place and 30 stacks change on their next plan.
- The "platform" folder has 900 resources, a 20 minute plan and no owner.
- New hires need a month to learn "how we do it here" because it is not written down.

## ⚡ In one minute

- **Layer** your estate: foundation -> platform -> app. Dependencies point one way.
- **Few golden modules**, small and boring, versioned and owned.
- **Name and label** everything by one rule, in one module.
- **Pin versions** of Terraform, providers and modules; upgrade on a schedule.
- **Guardrails over guidelines**: validation, policy, CODEOWNERS, CI.
- **Choose patterns on purpose** using the decision guide at the end. Add complexity only when pain shows up.

## 📖 Words you'll see

| Word | Meaning |
| --- | --- |
| **Layer** | A group of stacks that change at a similar speed, depending only on layers below. |
| **Golden module** | A blessed, owned, tested module that teams are expected to use. |
| **Paved road** | The easy, supported way to do something. Leaving it is allowed but costs you support. |
| **Naming convention** | A rule for how names are built. |
| **Labels** | Key-value tags on cloud resources for cost, ownership, filtering. |
| **Semver** | `MAJOR.MINOR.PATCH` version numbers. Major = breaking. |
| **Guardrail** | An automatic check that blocks a bad change. |
| **Catalogue** | A list of all stacks with owner, layer and status. |
| **Anti-pattern** | A common habit that causes trouble. |

## 🛠️ Before you start

This module assumes you know:

- Modules, variables with validation, outputs (module 05).
- Remote state and environment layouts (modules 03 and 04).
- Splitting stacks (module 19).

Cost: **free**. The hands-on example in `example-layout/` uses only `terraform_data` and plans/applies locally.

Terraform 1.9 or newer.

## 1. The three layers

This is the most useful picture in the whole course.

```text
+--------------------------------------------------------------+
| APP layer        (daily)   product teams                      |
|   Cloud Run services, databases, buckets, app IAM             |
+--------------------------------------------------------------+
                       reads outputs from  |
                                           v
+--------------------------------------------------------------+
| PLATFORM layer   (monthly) platform team                      |
|   GKE, shared load balancers, DNS, logging, monitoring        |
+--------------------------------------------------------------+
                       reads outputs from  |
                                           v
+--------------------------------------------------------------+
| FOUNDATION layer (yearly)  platform / network / security      |
|   org, folders, projects, shared VPC, org policies, state     |
+--------------------------------------------------------------+
```

Rules:

1. **Arrows only point down.** App reads platform; platform reads foundation. Never the other way.
2. **Each layer = its own stacks, state, service account and owners.**
3. **Faster layers are smaller.** The app layer is tiny per stack (one app, one environment).
4. **A layer exposes a contract**: a few outputs, documented, treated like an API (module 19).

The folder `example-layout/layers/` has the smallest possible version.

## 2. Repository layout that works

```text
repo/
  modules/                 # golden modules, or a separate repo with tags
    standard_labels/
    network/
  layers/
    foundation/            # one stack (or one per env)
    platform/
    app/
  policy/                  # conftest or Sentinel rules (module 17)
  .github/
    CODEOWNERS
    workflows/
```

Real organisations add an environment level:

```text
live/
  prod/
    foundation/
    platform/
    app-shop/
  staging/
    ...
```

Environment-specific values (project id, sizes) live in each stack's own small config; the **logic** lives in modules. A stack folder should be almost only module calls.

### What goes in a stack folder?

| File | Purpose |
| --- | --- |
| `versions.tf` | Terraform and provider version constraints, backend |
| `variables.tf` | Typed inputs with descriptions and validation |
| `main.tf` | Module calls and a few resources |
| `outputs.tf` | The contract |
| `locals.tf` | (Optional) derived values |

One concern per file once a file passes about 150 lines (for example `iam.tf`, `network.tf`). Do not create 40 tiny files either.

## 3. Golden modules

A golden module is small and has one job. Example from this folder: `standard_labels`.

```hcl
variable "environment" {
  description = "One of dev, staging, prod."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

output "labels" {
  value = {
    team        = var.team
    environment = var.environment
    layer       = var.layer
    managed_by  = "terraform"
  }
}
```

Line by line:

- The **validation** stops a typo like `production` at plan time, before it spreads into names.
- The **output** is the one definition of "which labels everything carries". Change it once, every stack gets it at next upgrade.

What makes a module golden:

| Property | Why |
| --- | --- |
| Owner (team and contact) | Someone answers questions and fixes bugs |
| Semantic versions and changelog | Consumers can plan upgrades |
| Typed variables with validation | Fails early with a clear message |
| Outputs as a contract | Others rely on them |
| Tests (module 16) | You can change it safely |
| Examples folder | Learning by copying |
| Secure defaults | The easy path is the safe path |
| No provider blocks inside | Callers pass providers (module 08) |

Resist the urge to make one giant "mega module" with 80 variables. A module that tries to do everything is hard to change and hard to understand (module 05).

## 4. Naming and labels

Pick **one** naming rule and put it in code, not in a wiki.

A typical pattern:

```text
{team}-{environment}-{component}-{index}
shop-prod-web-01
```

Notes:

- Include things you will want to **filter by** (team, environment). Do not include things that change (a person's name, a date).
- Cloud limits differ: GCP resource names are usually lowercase letters, digits and dashes, often up to 63 characters. Some resources (service accounts) have shorter limits (6 to 30). Build names in a module that checks length.
- Names that cannot change (for example many GCP resources) are part of identity: renaming means replacing. Choose carefully the first time.
- Globally unique names (buckets): add a stable suffix, for example from `random_id`, and keep it in state.

**Labels** (GCP key-value tags) should always include:

| Label | Purpose |
| --- | --- |
| `team` | Who to contact; cost split |
| `environment` | Filtering; policy |
| `layer` or `stack` | Which Terraform stack owns it (find orphans) |
| `managed_by` | `terraform`; helps spot hand-made resources |
| `cost_center` | Billing exports |

GCP label rules: lowercase letters, digits, underscores and dashes; keys start with a letter; limited length and count. Check the docs for current limits. Enforce the labels with policy (module 17) and with the golden labels module.

## 5. Versioning policy

Write down a short policy and enforce it.

| Thing | Rule |
| --- | --- |
| Terraform | `required_version = ">= 1.9.0, < 2.0.0"` plus the exact version in CI |
| Providers | `~> 6.0` (allow minor, pin major) and commit `.terraform.lock.hcl` |
| Modules | Git tag or registry version, never a branch: `?ref=v1.4.0` |
| Module versions | Semver. Breaking = major. `moved` blocks for renames |
| Upgrade cadence | A named owner and a quarterly slot |
| Deprecations | Zero warnings goal; track in CI |

Registry modules use `version = "~> 1.4"`. Git modules use `?ref=`. Pin tightly in prod stacks, loosely in dev if you want early warning.

## 6. Safety by default

Add to code, once, so everyone benefits.

```hcl
resource "google_sql_database_instance" "main" {
  # ...
  deletion_protection = true # provider-level protection (see the resource docs)

  lifecycle {
    prevent_destroy = true # Terraform-level protection
  }
}
```

(Argument names depend on the resource; always check the registry page.)

Other defaults:

- **Validation** on variables that become names or ranges.
- **Preconditions** on module inputs that depend on each other (module 07).
- **Outputs marked `sensitive`** when they hold secrets (module 09).
- **Least privilege** service accounts per stack.
- **Policy as code** in CI that rejects public buckets and open firewalls (module 17).

## 7. Anti-patterns (and what to do instead)

| Anti-pattern | Why it hurts | Instead |
| --- | --- | --- |
| God module (50+ variables) | Hard to change, test, understand | Small modules, compose them |
| God stack (everything in one state) | Slow, scary, no ownership | Layers and stacks (module 19) |
| Copy-pasted env folders that drift | Prod differs from dev, secretly | Same modules, different inputs |
| Provider blocks in child modules | Cannot loop or remove modules cleanly | Providers passed by the root |
| `count` with lists of changing items | Index shifts, resources replaced | `for_each` with stable keys |
| `-target` in normal use | State and code diverge | Smaller stacks |
| Hard-coded project ids and regions | Cannot reuse | Variables, per-env inputs |
| Business logic in shell provisioners | Fragile, not in plan | Providers; or handoff to other tools (module 10) |
| Secrets in variables or code | Leaks into state and Git | Secret Manager, ephemeral values (module 09) |
| Branch-pinned modules | Unreviewed changes appear | Tags |
| "We'll add labels later" | Never happens; costs are unowned | Golden labels module on day one |

## 8. A decision guide

Use this when someone asks "should we do X?". Start simple; move down the table only when the pain is real.

| Question | Default | Move to this when |
| --- | --- | --- |
| How many states? | One per environment | Plans are slow, or teams collide: layers, then stack per app (module 19) |
| How do envs differ? | Directory per env + shared modules | You have 10+ envs and heavy duplication: Terragrunt or Stacks (modules 04, 19) |
| Workspaces? | Avoid for prod and non-prod split | Short-lived copies of identical environments (module 04) |
| Where do modules live? | Same repo, `modules/` folder | 3+ teams share them: own repo with tags or private registry (module 05) |
| How to share data across stacks? | Outputs via remote state | Trust boundaries: data sources or published contracts (module 19) |
| CI engine? | GitHub Actions or GitLab CI | Many repos need locks, comments: Atlantis or HCP Terraform (module 18) |
| Policy tool? | `validate`, checkov, org policies | Custom rules on plans: OPA/conftest or Sentinel (module 17) |
| Test depth? | `validate` + `fmt` + `terraform test` plan mode | Shared modules: apply-mode tests, Terratest (module 16) |
| Secrets? | Secret Manager, never in code | Always (module 09) |
| Cluster + workloads? | Separate stacks | Always (module 15) |
| Terraform or OpenTofu? | What your org already uses | Licence, state encryption, or vendor policy decide (module 20) |

A good rule: **every extra tool is a tax**. Add it when the pain it removes is bigger than its upkeep.

## 9. Make the rules self-enforcing

A wiki page is a wish. A check is a rule.

| Rule | Enforced by |
| --- | --- |
| Format | `terraform fmt -check` in CI |
| Valid code | `terraform validate` |
| Lint and best practice | tflint, checkov or trivy (module 16, 17) |
| Labels present | Policy on plan JSON (module 17) |
| Owners review | CODEOWNERS plus branch protection |
| No destroys of critical types | Policy that fails on `delete` of listed types |
| Version pins | A script or tool that fails if a module uses a branch ref |
| Docs up to date | `terraform-docs` in a pre-commit hook |
| Cost surprises | Infracost comment on PR (module 17) |

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| Strict golden-path modules only | Consistency; fast security fixes | Slower for unusual needs; platform team bottleneck | Regulated or large orgs |
| Allow raw resources in app stacks | Fast for product teams | Drift in standards; harder audits | Small orgs, low risk |
| Mono module repo with tags | Simple to find; one release flow | Tags cover all modules unless you use per-module tags | Early stage |
| One repo per module | Independent versions | Overhead; many repos | Many consumers |
| Private registry | Search, docs, versions | Another system to run | Large estates |
| Env directories + modules | Clear, explicit | Some repetition | Default |
| Terragrunt or Stacks | Less repetition | Learning, tooling lock-in | Many envs and stacks |

### Failure modes and blast radius

- **Module change fan-out.** An edit in a shared module affects all consumers. Mitigation: versions, canary rollouts.
- **Layer violations.** Foundation reads from app and you get a cycle that blocks bootstrap. Mitigation: enforce one-way reads by review.
- **Naming collisions.** Two stacks produce the same name; the second fails. Mitigation: a prefix with the stack identity.
- **Silent label drift.** Cost reports become wrong. Mitigation: policy.
- **Stale golden module.** The platform team is overloaded; modules rot. Mitigation: owners, SLAs, inner-source contributions.

### Limits

- Cloud naming and label limits vary per resource. Check the docs for each and enforce in the naming module.
- Module nesting too deep (more than about three levels) becomes hard to read.
- Registry and tag systems need discipline; there is no built-in enforcement of semver.

### Security

- Secure defaults inside golden modules (private networking, uniform bucket access, CMEK options).
- Separate service accounts per layer and per environment.
- Policy and review as controls, not trust.
- Keep production credentials out of developer laptops; use CI with short-lived tokens (module 18).

### Cost

- A paved road lowers cost by default sizes, labels for chargeback and lifecycle rules on storage.
- A platform team costs headcount; the saving is fewer incidents and faster onboarding. Measure both.
- Overbuilt tooling for a small estate costs more than the problem.

### What big teams do

- A **platform team** with a roadmap and a "golden module" backlog.
- **Inner source**: product teams may open PRs to golden modules; owners review.
- **Catalogue** of stacks (owner, layer, last apply, drift state).
- **Scheduled upgrade train** for Terraform, providers and modules.
- **Exceptions are explicit**: a short document and an expiry date.
- **Architecture decision records** for big choices (why Terragrunt, why layers).

## 🧪 Hands-on

You will apply the three-layer example locally and watch a validation rule protect you. Free.

Folders:

```text
example-layout/
  modules/standard_labels/    # golden module with validation
  modules/network/            # small stand-in module
  layers/foundation/          # layer 1
  layers/platform/            # layer 2 (needs network_name)
  layers/app/                 # layer 3 (needs cluster_name)
```

1. Go to the foundation layer and apply it:

   ```bash
   cd 22-best-practices-and-architecture-patterns/example-layout/layers/foundation
   terraform init
   terraform apply
   ```

   ✅ You should see: `Apply complete! Resources: 1 added` and `network_name = "platform-dev-vpc"`.

   **What just happened?** The `standard_labels` module built a name prefix (`platform-dev`) and labels. The `network` module used both.

2. Apply the platform layer, passing the contract value from step 1 by hand:

   ```bash
   cd ../platform
   terraform init
   terraform apply -var="network_name=platform-dev-vpc"
   ```

   ✅ You should see: `cluster_name = "platform-dev-cluster"`.

   In real life this value comes from remote state or a data source. Here the `-var` stands in for the contract.

3. Apply the app layer:

   ```bash
   cd ../app
   terraform init
   terraform apply -var="cluster_name=platform-dev-cluster"
   ```

   ✅ You should see: `app_name = "shop-team-dev-shop"`.

4. Test the guardrail. Change the environment to a typo:

   ```bash
   terraform plan -var="cluster_name=x" -var="environment=production"
   ```

   ✅ You should see: `Error: Invalid value for variable` ... `environment must be dev, staging or prod.` (the module's message).

   **What just happened?** The validation in the golden module stopped a bad value at plan time, before any resource could carry a wrong name.

5. Test the other validation: a bad team name would be refused too. Open `layers/app/main.tf`, change `team = "shop-team"` to `team = "Shop Team"` and run `terraform plan -var="cluster_name=x"`.

   ✅ You should see: `team must be lowercase letters, digits and dashes, 3 to 31 characters.` Change it back.

6. Read the three `main.tf` files side by side. Notice:
   - each layer is tiny and almost only module calls;
   - arrows point one way (app needs cluster_name, platform needs network_name);
   - labels carry the `layer` so you can find who owns a resource.

## 🧹 Clean up

Destroy in reverse order:

```bash
cd ../app && terraform destroy -var="cluster_name=platform-dev-cluster"
cd ../platform && terraform destroy -var="network_name=platform-dev-vpc"
cd ../foundation && terraform destroy
cd ../.. && rm -rf layers/*/.terraform layers/*/.terraform.lock.hcl layers/*/terraform.tfstate*
```

## ⚠️ Common mistakes

1. **Layer cycles**: lower layers reading from higher ones.
2. **God modules** that expose every possible argument.
3. **Naming without a module.** Rules in a wiki drift.
4. **Branch refs for modules** (`?ref=main`).
5. **No owners.** Every module and stack needs a named team.
6. **Too many layers or stacks too early.**
7. **Making exceptions without an expiry date.**
8. **Rules that are advice only**: no CI check, no enforcement.

## ✅ Check yourself

**Q1.** Name the three layers and which way dependencies point.

<details><summary>Answer</summary>
Foundation, platform, app. App depends on platform, platform depends on foundation. Never the reverse.
</details>

**Q2.** Why pin module sources to a tag and not a branch?

<details><summary>Answer</summary>
A branch changes under you, so a plan may show unreviewed changes. A tag is a fixed version, so upgrades are deliberate.
</details>

**Q3.** What does variable validation give you that a comment does not?

<details><summary>Answer</summary>
It fails at plan time with a clear message, so bad input never reaches resources.
</details>

**Q4.** Which labels would you require on every resource, and why?

<details><summary>Answer</summary>
team (contact and cost), environment, layer or stack (find the owner in Terraform), managed_by (spot hand-made resources), and a cost centre if billing needs it.
</details>

**Q5 (architect).** A platform team of four supports 60 product teams. How do you avoid becoming a bottleneck?

<details><summary>Answer</summary>
Self-service golden modules and pipeline templates, inner-source contributions with review, clear SLAs, documented exceptions with expiry, and guardrails in CI so the team reviews fewer changes by hand.
</details>

**Q6 (architect).** When would you choose to allow a team to leave the paved road?

<details><summary>Answer</summary>
When the need is real and not served by a module, the team accepts ownership of risk and upgrades, security review passes, and the exception is recorded with an expiry so it either becomes a module or ends.
</details>

## 🎤 Interview questions

<details><summary>How do you structure Terraform for a large organisation?</summary>
Layers (foundation, platform, app), stacks per app and environment, golden versioned modules, policy and CODEOWNERS, per-stack identities and pipelines.
</details>

<details><summary>What is a golden module?</summary>
A small, owned, versioned, tested module that encodes the approved, secure way to build something. Teams are encouraged to use it instead of raw resources.
</details>

<details><summary>How do you enforce naming and labelling?</summary>
In a shared module with validation, plus policy checks on the plan JSON in CI.
</details>

<details><summary>What are common Terraform anti-patterns?</summary>
God modules and stacks, drifting copy-pasted environments, provider blocks in modules, count over changing lists, heavy `-target` use, secrets in code, branch-pinned modules.
</details>

<details><summary>How do you roll out a breaking module change?</summary>
New major version with a changelog and `moved` blocks where possible. Canary stacks first, then batches. Keep the old major supported for a window.
</details>

<details><summary>Do you always need Terragrunt or Stacks?</summary>
No. Start with plain Terraform, directories and modules. Add them when repetition across many stacks becomes the main cost.
</details>

## 📚 Official docs

- [Terraform recommended practices](https://developer.hashicorp.com/terraform/cloud-docs/recommended-practices)
- [Module development best practices](https://developer.hashicorp.com/terraform/language/modules/develop)
- [Google Cloud: best practices for using Terraform](https://cloud.google.com/docs/terraform/best-practices)
- [Cloud Foundation Toolkit modules](https://cloud.google.com/docs/terraform/blueprints/terraform-blueprints)
- [Semantic Versioning](https://semver.org/)
- [GCP labels requirements](https://cloud.google.com/resource-manager/docs/labels-overview)

**Previous:** [21-operations-debugging-and-recovery](../21-operations-debugging-and-recovery/Readme.md)  |  **Next:** [23-capstone-enterprise-platform-on-gcp](../23-capstone-enterprise-platform-on-gcp/Readme.md)
