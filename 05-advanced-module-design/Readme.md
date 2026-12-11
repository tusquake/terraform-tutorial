# Advanced Module Design  🏗️

> A module is an API that other people depend on. This lesson shows how to design one that is hard to misuse, easy to upgrade and safe to test.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~75 min | **Cost:** free (local only)

---

## 🧠 The big idea (real-world analogy)

Think of a **power tool with a safety guard**, such as a drill.

- The drill has a **small number of controls** (speed dial, direction switch). You do not need to know about the motor windings.
- It **refuses unsafe use**: it will not spin if the guard is open. (Validation.)
- It comes with a **model number and a manual**. A new model (v2) may work differently, so you do not swap it blindly into a job that depends on the old one. (Versioning.)
- It is **tested at the factory** before it ships. (Module tests.)
- A bad drill is one that has fifty switches, runs your whole workshop, and has its own wall socket built in. (A god module that sets up its own provider.)

| Analogy | Terraform term |
|---|---|
| Controls on the drill | Input variables |
| What the drill produces | Outputs |
| Safety guard | `validation`, `precondition`, `postcondition` |
| Model number and manual | Version tag and README |
| Factory test | `terraform test` |
| Plugging into the wall | Provider configuration (which the **caller** supplies) |

> 💡 **Where the analogy breaks:** a drill is replaced by buying a new one. A module "upgrade" changes things **already running** in your cloud. A breaking change in a module can mean destroying real resources.

---

## 🤔 Why does this matter at scale?

What goes wrong in real teams:

- Twenty teams use `module "network"`. Someone changes a variable name. Nineteen pipelines fail on the same Monday.
- A module has 80 variables. Nobody knows which are needed, and bugs hide in the combinations.
- A module contains its own `provider "google"` block. When a team tries to remove one instance, Terraform errors: it cannot destroy resources without the provider that created them.
- A module is "clever": takes a map of `any`, guesses types, and fails 40 lines later with a message nobody can read.
- A module is sourced with `?ref=main`. A merge to main changes production on the next apply, without a review.
- No tests. Each upgrade is "try it in dev and pray".

Good module design turns an internal library into a **product** with users, a contract and a release process.

---

## ⚡ In one minute

- A module's **variables and outputs are its public contract**. Everything else is private.
- Prefer **typed objects** with `optional(type, default)` over `any` and giant maps.
- **Validate early**: `validation` for inputs, `precondition` and `postcondition` for assumptions about the real world, output `precondition` for guarantees.
- **Compose** small modules. Terraform has no inheritance. A module should take IDs of its dependencies as inputs rather than creating the world itself.
- **Never put a `provider` block inside a reusable module.** Declare `required_providers` only. The caller configures providers.
- **Version every module**: git tags or a registry, semantic versioning, changelog, `moved` blocks for refactors.
- **Test** modules: `terraform test` with plan-mode contract tests, plus a few real apply tests in CI.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Root module** | The folder where you run `terraform`. |
| **Child module** | A module called by another with a `module` block. |
| **Contract** | What callers can rely on: variable names/types, output names/shapes, behaviour. |
| **Breaking change** | A change that can make existing callers fail or change real resources. |
| **Semantic versioning** | `MAJOR.MINOR.PATCH`. Major = breaking, minor = new features, patch = fixes. |
| **Composition** | Building something big by wiring small parts together. |
| **God module** | One module that does everything and has too many knobs. |
| **`optional()`** | Marks an object attribute as not required, with an optional default. |
| **Nullable** | Whether a variable may be set to `null`. |
| **Module registry** | A catalogue with versions. Public: registry.terraform.io. Private: HCP Terraform or your own. |
| **Contract test** | A test that checks a module's promises (defaults, rejected inputs) without building real infrastructure. |

---

## 🛠️ Before you start

This lesson **assumes you already know**:

- How to write and call a simple module (`source`, inputs, outputs).
- Variable `type`, `default`, `description`, `sensitive`.
- `for_each`, `locals`, `merge`, `jsonencode`.
- Basic `required_providers`.

You need Terraform **1.9 or newer** (a validation that refers to another variable needs 1.9). `terraform test` needs 1.6 or newer.

**Cost:** free. The module just writes JSON files with the `local` provider.

Layout of this folder:

```
05-advanced-module-design/
├── main.tf                         # the ROOT: wires services together
└── modules/service_config/
    ├── versions.tf                 # required_version + required_providers, no provider block
    ├── variables.tf                # typed inputs with validation
    ├── main.tf                     # the work
    ├── outputs.tf                  # the contract, with a guarantee
    └── tests/validation.tftest.hcl # contract tests
```

---

## 1. Where to draw the boundary

The hardest module question is "what belongs together?". Use these tests.

**Test 1: one sentence.** Can you describe the module in one sentence **without "and"**? "Creates a service's runtime config" is good. "Creates the network and the database and the app and the alerts" is a god module.

**Test 2: shared lifecycle.** Things that are created, changed and destroyed **together** belong together. A subnet and its routes: yes. A VPC and every app that lives in it: no.

**Test 3: one owner.** If two teams edit the same module for unrelated reasons, split it.

**Test 4: would a user want half of it?** If callers constantly need only part, you will end up with an `enable_x` flag for every part. Split into modules instead.

**Test 5: is it a real abstraction?** A module that wraps **one** resource and passes every argument through adds nothing. It is a maintenance cost with no benefit. A good module **adds opinion**: safe defaults, naming rules, labels, guard rails.

### Sizes that work

| Layer | Example | Typical size |
|---|---|---|
| **Resource module** (thin, opinionated) | `bucket` with safe defaults | 1 to 5 resources |
| **Component module** | `gke_cluster` with node pools | 5 to 25 resources |
| **Composition** (root or "blueprint") | The app environment wiring components | Calls 3 to 10 modules |

---

## 2. Composition over inheritance

Terraform has **no inheritance**. You cannot "extend" a module. You can only **call** it and **wire** modules together. That is a feature.

### Dependency inversion: pass in, do not create

Bad (the module builds its own network):

```hcl
module "app" {
  source = "./modules/app"
  # inside: creates a VPC, a subnet, firewall rules, then the app
}
```

Good (the module receives the network):

```hcl
module "network" {
  source = "./modules/network"
}

module "app" {
  source     = "./modules/app"
  network_id = module.network.network_id
  subnet_id  = module.network.subnet_id
}
```

Why it matters:

- The app module can be used with a network created by a different team, in a different state, or by hand.
- You test the app module by giving it a fake or existing network.
- Lifecycles stay separate.

In this lesson's root, the module takes plain inputs and returns a summary. The **root** decides how to combine services (`for_each` over a map). That is composition.

### Wiring by outputs

```hcl
module "service" {
  for_each = var.services
  source   = "./modules/service_config"
  ...
}

output "summaries" {
  value = { for name, m in module.service : name => m.summary }
}
```

Callers use only outputs. They never reach inside with `module.service["web"].local_file.config`. (Terraform does not even allow that.) That is how the internals stay free to change.

---

## 3. Typed inputs: from strings to objects

### Level 1: primitives

```hcl
variable "replicas" {
  type    = number
  default = 1
}
```

Fine for single values.

### Level 2: collections of primitives

```hcl
variable "labels" {
  type     = map(string)
  default  = {}
  nullable = false
}
```

`nullable = false` means "if the caller passes `null`, use the default instead". It stops `merge(null, ...)` surprises.

### Level 3: objects with `optional()`

```hcl
variable "ports" {
  type = map(object({
    port     = number
    protocol = optional(string, "tcp")
    public   = optional(bool, false)
  }))
}
```

Read it slowly:

- `map(object({...}))`: a map whose **keys** are names you choose (`http`, `grpc`), and whose **values** are objects with a fixed shape.
- `port = number`: **required** in each object.
- `optional(string, "tcp")`: may be left out. If left out, Terraform fills in `"tcp"` before your code sees it.
- `optional(bool)` with **no** default fills in `null`.

Callers can write the short form:

```hcl
ports = {
  http = { port = 8080 }
  grpc = { port = 9090, protocol = "tcp", public = true }
}
```

and inside the module `var.ports["http"].protocol` is `"tcp"`. No `lookup()` or `try()` clutter in your logic.

### A whole object variable with defaults

```hcl
variable "resources" {
  type = object({
    cpu       = optional(number, 1)
    memory_mb = optional(number, 512)
  })
  default  = {}
  nullable = false
}
```

The `default = {}` works because every attribute is optional with its own default. A caller may pass `{ cpu = 2 }` and get `memory_mb = 512`.

### Why not `any`?

`type = any` accepts anything. Errors move **inside** the module, where messages are confusing. Use `any` only when you must pass through a structure you do not interpret (rare). Prefer explicit objects. If the shape is truly open, document the keys.

### Secrets and sensitive values

`sensitive = true` hides a value in CLI output. It **does not** keep it out of state (lesson 09).

---

## 4. Validation: fail early and clearly

### Variable validation

```hcl
variable "name" {
  type = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,29}$", var.name))
    error_message = "name must start with a letter and use only a-z, 0-9 and dashes (3 to 30 characters)."
  }
}
```

- `condition` must be **true** for the input to be accepted.
- `can(...)` turns an error (a regex that fails to match raises one) into `false`. This is the standard idiom for "does this expression work?".
- Write `error_message` like a sentence for a human. Say what is allowed, not just "invalid".

### Several rules

You can have multiple `validation` blocks on one variable. Each reports its own message. Put the clearest first.

### Rules over every element

```hcl
validation {
  condition     = alltrue([for p in values(var.ports) : p.port >= 1 && p.port <= 65535])
  error_message = "Every port number must be between 1 and 65535."
}
```

`alltrue([...])` of a `for` expression is the standard way to check every item.

### A rule that reads another variable (Terraform 1.9+)

```hcl
variable "replicas" {
  type = number

  validation {
    condition     = var.environment != "prod" || var.replicas >= 2
    error_message = "In prod, replicas must be at least 2."
  }
}
```

Before 1.9, a validation could only refer to **its own** variable, and teams hid such rules in `locals` or resource preconditions. Now it is a normal rule. Check your minimum `required_version` before you use it.

### Preconditions and postconditions

Validation sees **inputs**. Conditions check **assumptions about the real or computed world**.

```hcl
resource "local_file" "config" {
  # ...
  lifecycle {
    precondition {
      condition     = length(var.ports) > 0
      error_message = "A service must expose at least one port."
    }
  }
}
```

- **`precondition`**: checked **before** the resource is planned or applied. Use it for "what must be true for this to make sense".
- **`postcondition`**: checked **after**. Use it for "what must be true of the result" (for example the created subnet is in the expected region).

### Output preconditions: guarantees to callers

```hcl
output "summary" {
  value = { name = var.name, public_ports = local.public_ports }

  precondition {
    condition     = length(local.public_ports) <= 2
    error_message = "A service may expose at most 2 public ports."
  }
}
```

A `precondition` on an **output** says: "I refuse to hand out a value that breaks my promise". The caller gets the failure at the point of use.

### Which tool when?

| Tool | Checks | Runs | Good for |
|---|---|---|---|
| `variable validation` | One input (and, from 1.9, other variables) | As early as possible (plan start) | Shape, ranges, naming |
| `precondition` (resource) | Any expression, including data lookups | Before that resource | "This only makes sense if..." |
| `postcondition` (resource) | Resulting attributes | After create or read | Verify the provider did what you expected |
| output `precondition` | The value being exported | When outputs evaluate | Contract guarantees |
| `check` block (lesson 07) | Anything, **non-blocking** warning | After apply, and on plan | Ongoing health assertions |

---

## 5. Outputs as a contract

Outputs are how others use your module. Treat each output like a public function.

Rules:

1. **Add a `description`** to every variable and every output.
2. **Return objects, not 20 loose outputs**, when values belong together (`summary`). One stable object is easier to evolve than many names.
3. **Never remove or rename** an output in a minor version. Add the new one, keep the old one, announce a deprecation.
4. **Do not leak internals**: avoid returning whole resource objects (`value = local_file.config`). Callers will start to depend on attributes you did not mean to promise. Return exactly what you promise.
5. **Mark secrets** `sensitive = true`, and ask yourself if they should be output at all.
6. Newer Terraform versions can mark variables and outputs as **deprecated** with a message. Check the current docs for the exact argument and the minimum version before relying on it.

---

## 6. Providers and modules (the rule that saves you later)

**A reusable module declares what it needs. It does not configure it.**

```hcl
# modules/service_config/versions.tf  (GOOD)
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = ">= 2.5, < 3.0"
    }
  }
}
```

```hcl
# GOOD: root configures
provider "google" {
  project = var.project_id
  region  = var.region
}
```

```hcl
# BAD: inside a module
provider "google" {
  project = var.project_id
}
```

Why the bad version hurts:

- A module with its own `provider` block **cannot be used with `for_each`, `count` or `depends_on`** at the module call. (Terraform refuses.)
- If you remove the module call, Terraform needs the provider config **to destroy** what is inside. The config is gone with the module, so the destroy fails: "Provider configuration not present".
- Callers cannot choose projects, regions or credentials.

Version constraints inside modules should be a **range** (`>= 2.5, < 3.0`), not an exact pin. The **root** pins exactly via the lock file. If every module pinned exactly, you could never find one version that satisfies all.

If a module needs two different provider configurations (for example two regions), it declares `configuration_aliases` in `required_providers`, and the caller passes them with `providers = { ... }`. Lesson 08 covers it.

---

## 7. Versioning, sources and registries

### How callers point at a module

| Source | Example | Version control |
|---|---|---|
| Local path | `source = "../modules/app"` | None. Always latest. Fine for development. |
| Git with tag | `source = "git::https://example.com/acme/tf-modules.git//app?ref=v1.4.0"` | Pin with `ref=` (tag or commit). The `//app` part selects a subfolder. |
| Public registry | `source = "terraform-google-modules/network/google"` and `version = "~> 9.0"` | Registry versions with constraints. |
| Private registry (HCP Terraform or your own implementation) | `source = "app.terraform.io/acme/app/google"` and `version = "~> 1.4"` | Same as the registry, private. |
| Cloud Storage bucket | `source = "gcs::https://www.googleapis.com/storage/v1/BUCKET/path/module.zip"` | You publish zips and manage names yourself. |

The `version` argument only works with **registry** sources. For git, the version is in `?ref=`.

### Semantic versioning for modules

| Change | Bump |
|---|---|
| Rename or remove a variable or output | **Major** |
| Add a **required** variable | **Major** |
| Change a default so that real resources change | **Major** (or at least minor, with a loud note) |
| Make a resource be replaced | **Major** |
| Add an optional variable with a default that changes nothing | Minor |
| Add a new output | Minor |
| Fix a bug without changing the plan for existing users | Patch |

Add a `moved` block whenever you rename or restructure internals, so existing states keep working (lesson 02). That makes many "refactors" safe patch or minor releases.

### Release routine

1. Change the module in a branch. Run `fmt`, `validate`, `terraform test`.
2. Update README and `CHANGELOG.md`. Say what **plan impact** the upgrade has.
3. Merge. Tag `vX.Y.Z`. (Optionally publish to a registry.)
4. Consumers bump the version in their roots and read the plan (lesson 04's promotion).

### Documentation

Generate input and output tables from code with a tool like `terraform-docs`, so docs never drift from variables. Keep an `examples/` folder with at least one runnable example. It doubles as a test.

---

## 8. Testing modules

Three layers, cheapest first:

| Layer | Tool | Costs | Catches |
|---|---|---|---|
| Static | `terraform fmt`, `validate`, linters | Seconds | Syntax, obvious mistakes |
| **Contract tests (plan mode)** | `terraform test` with `command = plan` | Seconds, no real resources | Defaults, validation rules, expected failures |
| Integration (apply mode) | `terraform test` with `command = apply`, or a throwaway project | Minutes, real resources | The module really works against the real API |

The test file in this lesson (`modules/service_config/tests/validation.tftest.hcl`) is a **contract test**:

```hcl
variables {
  name        = "web"
  environment = "dev"
  out_dir     = "out-test"
  ports = {
    http = { port = 8080 }
  }
}

run "rejects_bad_name" {
  command = plan

  variables {
    name = "Web_Service"
  }

  expect_failures = [var.name]
}
```

- Top-level `variables` set defaults for every `run`.
- Each `run` is one scenario. `command = plan` means "do not create anything".
- `assert { condition ... error_message ... }` checks expressions.
- `expect_failures = [var.name]` means the run **passes only if** that validation fails. This is how you test that guard rails work.

Lesson 16 goes deeper (mock providers, apply-mode tests, Terratest).

---

## 9. Anti-patterns (a field guide)

| Anti-pattern | Why it hurts | Better |
|---|---|---|
| **God module** (network, db, app, alerts in one) | Hard to test, every change risky, huge plans | Split by lifecycle; compose in the root |
| **Provider block inside a module** | Blocks `for_each`, breaks removal | `required_providers` only |
| **`any` everywhere** | Errors appear deep inside | Typed objects with `optional()` |
| **Pass-through wrapper** of one resource | Pure maintenance cost | Use the resource directly, or add real opinion |
| **Boolean flag per feature** (`create_x`, `create_y`, ...) | Combinatorial explosion, count tricks | Separate modules, or one flag with clear meaning |
| **`count` for optional resource, then `[0]` references everywhere** | Messy and fragile | `for_each` with a map or `one()` helper (lesson 06) |
| **Module that reads other stacks' state inside** | Hidden coupling | Take values as inputs |
| **Mutable source (`ref=main`)** | Silent change to prod | Pin tags |
| **Output that returns a whole resource** | Leaks internals, breaks callers on provider upgrade | Return a deliberate object |
| **Huge `locals` computing names from 10 inputs** | Opaque | Smaller modules, explicit inputs |
| **Hard-coded values (project IDs, regions)** | Not reusable | Inputs with sensible defaults |
| **Nested modules five levels deep** | Debugging nightmare, long addresses | Keep it flat; compose at the root |

---

## 🏗️ Architect's view

### Trade-offs

| Decision | Option | Pros | Cons | Choose when |
|---|---|---|---|---|
| Granularity | Many small modules | Reusable, testable, small blast radius | More wiring in roots | Platform libraries |
| | Few large modules | Easy to adopt, less wiring | Hard to change, flags multiply | A single team's private app |
| Input style | Many flat variables | Easy docs | Long call blocks | Few knobs |
| | Typed objects with `optional()` | Compact, grouped, defaults inside | Slightly harder to read at first | Most cases |
| | `any` / free map | Flexible | Weak contract, late errors | Only for pass-through |
| Distribution | Git tags | Simple, free | No UI, manual discovery | Small to mid orgs |
| | Private registry | Search, docs, version constraints | Needs HCP Terraform or a registry you run | Many teams |
| | Public community modules | Fast start, battle-tested | Opinions you did not choose, upgrade cadence | Common patterns; fork or wrap if you need control |
| Opinion | Strict (few options, safe defaults) | Safer, consistent | Teams ask for exceptions | Platform "golden path" |
| | Flexible (many options) | Fits more cases | Weak guard rails | Internal experts only |

### Failure modes and blast radius

| Failure | Blast radius | Prevention |
|---|---|---|
| Breaking change published as minor | Every consumer that auto-upgrades | Semver discipline, `~>` pins in roots, plan review |
| Module renames an internal resource without `moved` | Destroy and recreate in every consumer | `moved` blocks, tests that check plans on upgrade |
| Provider block inside module | Cannot remove or iterate that module | Lint rule that forbids it |
| Default changed to a destructive value | Consumers silently change on upgrade | Treat defaults as part of the contract |
| Test suite missing | Regressions found in production | Plan-mode contract tests in CI for every module |
| Registry/git outage | Pipelines cannot `init` | Vendor/mirror critical modules or cache |

### Limits

- Module nesting deeper than 3 levels makes addresses unreadable and plans noisy.
- A `module` call with `for_each` creates one instance per key. Keys must be known at plan time (lesson 06).
- `depends_on` on a module makes **everything** in it depend on the target, which can force big, unnecessary replacements. Prefer passing real values.
- Module outputs must be fully known to be used as `for_each` keys elsewhere.

### Security

- **Pin versions** and review upgrades like code.
- Secure the module source: branch protection, required reviews, signed tags where possible. A compromised module runs with your pipeline's credentials.
- Do not hard-code secrets or project IDs in modules.
- Build guard rails in: private IP by default, encryption on, public access off. Make the unsafe choice an explicit, named input.

### Cost

Modules do not cost money. A **bad default** does: a module that defaults to a large machine type or a multi-region bucket multiplies across every consumer. Default to the **cheap, safe** option.

### What big teams do

- A **platform team** owns "golden modules" with a documented contract, semver, a changelog and a deprecation policy.
- Roots **pin tags** and use a bot (Renovate or Dependabot) to propose upgrades with the plan attached.
- CI runs `fmt`, `validate`, a linter, and `terraform test` (plan-mode) on every module PR, plus a small nightly apply test in a scratch project.
- Policy checks forbid provider blocks in modules and unpinned sources.
- Modules live in a **modules repo** (or monorepo with per-module tags), roots live in a **live repo**.

---

## 🧪 Hands-on

Free and local. Work in this folder (`05-advanced-module-design`).

### 1. Plan and apply the composition

```bash
terraform init
terraform plan
```

✅ **You should see:** `Plan: 2 to add, 0 to change, 0 to destroy.` and an output `summaries` with `api` and `web`, each with merged labels (`environment`, `owner`, `service`).

```bash
terraform apply -auto-approve
cat out/dev-web.json
cat out/prod-api.json
```

✅ **You should see:** JSON files. In `dev-web.json` the `http` port has `"public":true` (we set it) and `"protocol":"tcp"` (the default filled in). `prod-api.json` shows `"resources":{"cpu":2,"memory_mb":512}`.

**What just happened?** The caller wrote `{ port = 8080, public = true }` only. `optional()` supplied the protocol default. The `resources` object was given only `cpu`; `memory_mb` came from its default.

### 2. Break a validation on purpose

Change `api`'s `replicas = 3` to `replicas = 1` in `main.tf` and run:

```bash
terraform plan
```

✅ **You should see:** `Error: Invalid value for variable` ... `In prod, replicas must be at least 2.` and a pointer to `modules/service_config/variables.tf`.

**What just happened?** A cross-variable validation (Terraform 1.9+) caught a rule that mixes `environment` and `replicas`. The failure appears at plan start, before any API call. Revert the change.

### 3. Break the output guarantee

Give `web` three public ports:

```hcl
ports = {
  http  = { port = 8080, public = true }
  https = { port = 8443, public = true }
  admin = { port = 9000, public = true }
}
```

```bash
terraform plan
```

✅ **You should see:** an error from the module output: `A service may expose at most 2 public ports.`

**What just happened?** The output `precondition` stopped the module from handing out a value that breaks its promise. Revert.

### 4. Try a bad name

Rename the `web` key in `var.services` default to `Web_Service` (for example edit the default map) and plan.

✅ **You should see:** `name must start with a letter and use only a-z, 0-9 and dashes`.

### 5. Run the module's contract tests

```bash
cd modules/service_config
terraform init
terraform test
cd ../..
```

✅ **You should see:**

```
tests/validation.tftest.hcl... in progress
  run "defaults_are_applied"... pass
  run "rejects_bad_name"... pass
  run "prod_needs_two_replicas"... pass
  run "rejects_empty_ports"... pass
tests/validation.tftest.hcl... tearing down
tests/validation.tftest.hcl... pass

Success! 4 passed, 0 failed.
```

**What just happened?** Each `run` planned the module with different inputs. Runs with `expect_failures` pass **only because** the validation failed. Nothing was created.

Now **break the module** to see the tests protect you: in `variables.tf` change `replicas >= 2` to `replicas >= 1` in the prod rule, run `terraform test` again, and watch `prod_needs_two_replicas` fail. Revert.

### 6. Refactor safely with `moved`

Inside `modules/service_config/main.tf`, rename `local_file.config` to `local_file.service_config` (also in `outputs.tf`). Run `terraform plan` at the root.

✅ **You should see:** for both services, a destroy and create of the file.

Now add to the module (new file `modules/service_config/moved.tf`):

```hcl
moved {
  from = local_file.config
  to   = local_file.service_config
}
```

```bash
terraform plan
```

✅ **You should see:** `module.service["web"].local_file.config has moved to module.service["web"].local_file.service_config` and `0 to add, 0 to change, 0 to destroy`.

**What just happened?** A `moved` block **inside the module** fixes every consumer's state at once. That is why modules should ship their own `moved` blocks. Without it, this "harmless rename" would be a breaking change for every caller.

### 7. See the version pin in action (reading exercise)

Imagine the module lived in git. Compare these two calls and decide which one is safe for production:

```hcl
# A
source = "git::https://example.com/acme/tf-modules.git//service_config?ref=main"

# B
source = "git::https://example.com/acme/tf-modules.git//service_config?ref=v1.4.0"
```

Answer: B. With A, a merge to `main` changes your next plan without any change in your repo.

---

## 🧹 Clean up

```bash
terraform destroy -auto-approve
rm -rf out .terraform .terraform.lock.hcl terraform.tfstate*
rm -rf modules/service_config/.terraform modules/service_config/.terraform.lock.hcl modules/service_config/out-test
rm -f modules/service_config/moved.tf
```

If you renamed things in step 6, revert them (or the `moved.tf` removal will leave a mismatch).

---

## ⚠️ Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `provider` block in a module | Cannot remove or loop over it | `required_providers` only |
| Exact provider pin (`= 2.5.1`) in a shared module | Version conflicts | A range in modules, exact pin via lock file in the root |
| Using `any` for convenience | Late, unreadable errors | Typed objects |
| Renaming a module resource without `moved` | Destroy and create for all callers | Add `moved` in the module |
| `ref=main` in production | Unreviewed changes | Pin tags |
| Forgetting `nullable = false` on maps | `merge(null, ...)` errors | Add `nullable = false` |
| Output returns the whole resource | Callers depend on internals | Return a deliberate object |
| Validation that only says "invalid" | Users cannot fix it | Say what is allowed |
| Defaults that are expensive | Cost multiplies across consumers | Cheap, safe defaults |

---

## ✅ Check yourself

**1. What does `optional(string, "tcp")` do inside an object type?**
<details><summary>Answer</summary>It makes the attribute optional for callers, and if they omit it Terraform sets it to <code>"tcp"</code> before the module logic sees it. Without a default, an omitted optional attribute is <code>null</code>.</details>

**2. Why must a reusable module not contain a `provider` block?**
<details><summary>Answer</summary>A module with its own provider configuration cannot be called with <code>for_each</code>, <code>count</code> or <code>depends_on</code>, and removing the module call leaves resources whose provider configuration vanished, so Terraform cannot destroy them. Callers also cannot choose project, region or credentials. Declare <code>required_providers</code> and let the root configure the provider.</details>

**3. Give one example where a `precondition` is better than a variable `validation`.**
<details><summary>Answer</summary>When the rule depends on something other than a single input, such as the result of a data lookup ("the chosen subnet must be in the same region as the instance"), or a computed local. Variable validation is for the shape and range of inputs.</details>

**4. You renamed a variable `size` to `machine_size` in a module. What kind of release is it, and how could you make it gentler?**
<details><summary>Answer</summary>A major release, because existing callers break. To soften it, add the new variable, keep the old one (deprecated, mapped to the new one when set) for a transition release, and announce the removal in the changelog.</details>

**5. (Architect) How do you stop 30 teams from consuming an untested module change?**
<details><summary>Answer</summary>Version with semver git tags or a private registry. Consumers pin tags and receive upgrades by pull request from a bot, with the plan attached. The module repo runs fmt, validate, lint and plan-mode contract tests on each PR, plus a scheduled apply test in a scratch project. Breaking changes need a major version and a migration note. Policy checks reject unpinned sources.</details>

**6. (Architect) A team wants one "platform" module that creates network, GKE, database and monitoring with 120 variables. How do you respond?**
<details><summary>Answer</summary>Explain the cost: huge blast radius, untestable combinations, slow plans and one owner for unrelated lifecycles. Propose component modules for each concern (network, cluster, database, monitoring), each with a small typed contract, plus a composition (blueprint) that wires them and sets the golden-path defaults. Callers can use the blueprint or pick individual components, and each part can be versioned and tested separately.</details>

---

## 🎤 Interview questions

**Q1. How do you design a module's interface?**
<details><summary>Answer</summary>Few, typed inputs with descriptions and safe defaults, objects with <code>optional()</code> for related settings, validation for early failure, a small set of stable outputs (often one summary object), and no provider configuration inside. Inputs and outputs are the contract and follow semver.</details>

**Q2. What changes count as breaking for a module?**
<details><summary>Answer</summary>Removing or renaming a variable or output, adding a required variable, changing a default so that real resources change, causing replacement of existing resources, or changing an output's shape. Internal renames are non-breaking only if a <code>moved</code> block is shipped.</details>

**Q3. How do you test a Terraform module?**
<details><summary>Answer</summary>Static checks (fmt, validate, lint), plan-mode <code>terraform test</code> contract tests including <code>expect_failures</code> for guard rails, and apply-mode integration tests (or Terratest) in a disposable project. Examples folders double as tests.</details>

**Q4. Why do shared modules use version ranges for providers but roots pin exactly?**
<details><summary>Answer</summary>If every module pinned an exact provider version, no single version would satisfy them all. Modules state a compatible range. The root's lock file records the one exact version actually used, giving reproducibility.</details>

**Q5. What is wrong with `depends_on` on a module call?**
<details><summary>Answer</summary>It makes every resource and data source inside the module depend on the target. That can delay data reads until apply and cause large unnecessary replacements. It hides the real dependency. Prefer passing the specific value the module needs, which creates a precise edge.</details>

**Q6. Composition versus inheritance in Terraform?**
<details><summary>Answer</summary>Terraform has no inheritance. You compose: small modules take dependencies as inputs and expose outputs, and a root or blueprint wires them. This keeps lifecycles separate and each part testable.</details>

---

## 📚 Official docs

- Module development: https://developer.hashicorp.com/terraform/language/modules/develop
- Standard module structure: https://developer.hashicorp.com/terraform/language/modules/develop/structure
- Input variables, validation and `optional()`: https://developer.hashicorp.com/terraform/language/values/variables
- Custom conditions (precondition and postcondition): https://developer.hashicorp.com/terraform/language/expressions/custom-conditions
- Providers within modules: https://developer.hashicorp.com/terraform/language/modules/develop/providers
- Module sources: https://developer.hashicorp.com/terraform/language/modules/sources
- `terraform test`: https://developer.hashicorp.com/terraform/language/tests
- Refactoring with `moved`: https://developer.hashicorp.com/terraform/language/modules/develop/refactoring

---

**Previous:** [04 – Environment strategies, workspaces and layouts](../04-environment-strategies-workspaces-and-layouts/Readme.md)  |  **Next:** [06 – Complex types, for_each and dynamic blocks](../06-complex-types-for-each-and-dynamic-blocks/Readme.md)
