# 07 - Lifecycle, Dependencies and Safe Changes  🏗️

> Control the order Terraform works in and the guard rails around each resource, so a change can never surprise you in production.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (local files only, nothing to destroy in the cloud)

---

## 🧠 The big idea (real-world analogy)

Think of a **hospital operating theatre**.

Before surgery there is a checklist. The nurse does not need to be told "wash hands before gloves": that order is obvious from the task. But some things are not obvious, so they are written down ("do not start until the blood is in the fridge"). Some patients have a wristband that says **do not operate without a senior doctor**. And for a big change, the team prepares the second theatre **before** wheeling the patient out of the first one.

| Theatre | Terraform |
|---|---|
| Obvious order ("gloves need hands washed") | **Implicit dependency** (one resource reads another's attribute) |
| Written-down order nobody could guess | **`depends_on`** (explicit dependency) |
| Prepare the second theatre first | **`create_before_destroy`** |
| Wristband "do not operate" | **`prevent_destroy`** |
| "Ignore the patient's old tattoo" | **`ignore_changes`** |
| "If the heart valve is replaced, replace the tubing too" | **`replace_triggered_by`** |
| Pre-op check and post-op check | **`precondition` / `postcondition`** |
| Monitoring screen that beeps but never stops surgery | **`check` block** |

**Where the analogy breaks:** a theatre team can improvise. Terraform cannot. It only knows what the graph and your rules tell it, so a missing rule means a silent wrong order or an unwanted delete.

---

## 🤔 Why does this matter at scale?

Without these tools, real teams hit the same incidents again and again:

- A database was renamed in code. The plan said "replace". Someone skimmed it. The database was dropped and recreated empty.
- A load balancer was replaced **destroy-first**. Users saw 2 minutes of errors.
- An autoscaler changed `desired_count` at 3 a.m. Terraform "fixed" it back at the next apply and caused an outage.
- A `depends_on` was added "just to be safe" on a module. Every plan now shows `(known after apply)` everywhere and wants to replace half the stack.
- Someone ran `terraform apply -target=...` to "just fix one thing" and left state out of step with code for a month.

The theme: **Terraform does what the plan says, and the plan reflects only what you told it.** These features are how you tell it more.

---

## ⚡ In one minute

- **Implicit dependency** = reference another resource's attribute. Always prefer it.
- **`depends_on`** = a last resort for hidden dependencies. It has a real cost.
- **`create_before_destroy`** = new first, old second. Needed for zero-downtime, but names must not clash.
- **`prevent_destroy`** = a plan that would delete this resource fails. It is a seatbelt, not a lock.
- **`ignore_changes`** = let another system own an attribute.
- **`replace_triggered_by`** = rebuild B when A changes.
- **`precondition` / `postcondition`** = stop the run when assumptions break. **`check`** = warn only.
- **`-replace`** is the modern replacement for `taint`. **`-target`** is for emergencies only.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Dependency graph** | The map of "who must happen before whom". |
| **Implicit dependency** | Order inferred because one resource uses another's value. |
| **Explicit dependency** | Order you declare with `depends_on`. |
| **Replace** | Destroy then create (or create then destroy). Shown as `-/+` or `+/-` in a plan. |
| **In-place update** | Change the existing object. Shown as `~`. |
| **Forces replacement** | An argument that cannot be changed on a live object, so a change means a replace. |
| **Known after apply** | A value Terraform cannot know until the resource exists. |
| **Lifecycle block** | The `lifecycle { ... }` block inside a resource that changes how Terraform treats it. |
| **Blast radius** | How much can break if this change goes wrong. |

---

## 🛠️ Before you start

**Assumed you can already:** write resources and variables, run `plan` / `apply`, read the `+ ~ -` symbols in a plan, and use `count` / `for_each`. You know that Terraform builds a graph (module 01 goes deep on this).

**You need:** Terraform 1.9 or newer. No account, no cloud. The code uses `local`, `random` and `terraform_data`.

> I checked the code with `terraform validate`. Applying is something you do yourself in the Hands-on section.

**Files in this folder:** `main.tf` (one example per feature), `variables.tf`, `outputs.tf`, `versions.tf`.

---

## 1. Dependencies: how Terraform decides the order

### 1.1 Implicit dependencies (the normal case)

```hcl
resource "random_pet" "name" {
  length = 2
}

resource "local_file" "config" {
  filename = "${path.module}/out/config.txt"
  content  = "app: ${random_pet.name.id}\nport: ${var.port}\n"
}
```

Line by line:

- `random_pet.name` has no inputs from others. It can start immediately.
- `local_file.config` uses `random_pet.name.id` inside `content`. Terraform sees the reference while **parsing**, before any API call.
- So an edge is drawn: `config` depends on `name`.

What this gives you for free:

1. **Create order:** pet first, file second.
2. **Destroy order:** reversed. File first, pet second.
3. **Parallelism:** resources with no edge between them run at the same time (default 10 at once).

```mermaid
graph LR
  A[random_pet.name] --> B[local_file.config]
  C[local_file.after_config] -. depends_on .-> B
```

### 1.2 What a reference really depends on

A reference to an **attribute** (`x.y.id`) makes the whole resource a dependency. Terraform does not track per attribute. So if `x` is replaced, everything that mentions any attribute of `x` is re-evaluated and may show `(known after apply)`.

A subtle point: when a value becomes "known after apply", dependants of it cannot be fully planned. That is normal and not an error, but it is why a long chain of dependencies makes plans hard to read.

### 1.3 Explicit dependencies with `depends_on`

```hcl
resource "local_file" "after_config" {
  filename   = "${path.module}/out/after-config.txt"
  content    = "I am created after config.txt"
  depends_on = [local_file.config]
}
```

This file does not read anything from `config`. If there were a real hidden link (for example, an IAM permission that must exist before a service starts, but the service does not mention it) you would use this.

**Real GCP example of a hidden dependency:**

```hcl
resource "google_project_iam_member" "can_pull" {
  # ...gives the service account permission to read images...
}

resource "google_cloud_run_v2_service" "app" {
  # ...uses that service account, but only by email string...
  depends_on = [google_project_iam_member.can_pull]
}
```

The service uses the account email, not the IAM binding. Terraform cannot see the link, so you declare it.

### 1.4 The hidden cost of `depends_on`

| Problem | Why it happens |
|---|---|
| Values become "known after apply" | With `depends_on` on a **data source**, Terraform defers the read until apply if anything it depends on has pending changes. |
| Plans get noisy | A dependency on a whole **module** means every resource in the module waits, and any change inside the module may touch the dependants. |
| Perpetual diffs | A dependant that reads a data source can show a change on every plan. |
| Unneeded replacements | A dependant may be replaced because an upstream thing changed that it never cared about. |

**Rule of thumb:** prefer a reference over `depends_on`. If you must use `depends_on`, point at the **narrowest resource**, never at a whole module, and write a comment saying what hidden link it protects.

```hcl
# BAD: the whole module is a dependency
depends_on = [module.network]

# BETTER: depend on the one thing that matters
depends_on = [module.network.nat_ready]   # an output that references the NAT resource
```

> Trick: expose a purposeful output (for example `output "nat_ready" { value = google_compute_router_nat.nat.id }`). Using that output gives you a normal implicit dependency with no `depends_on` at all.

---

## 2. Replacements: understanding `-/+` and `+/-`

When you change an argument that cannot be edited in place, Terraform marks it **forces replacement**:

```text
  # terraform_data.service must be replaced
-/+ resource "terraform_data" "service" {
      ~ id = "abc" -> (known after apply)
      ~ triggers_replace = [ "1.0.0" ] -> [ "2.0.0" ] # forces replacement
```

The symbols tell you the **order**:

| Symbol | Meaning |
|---|---|
| `-/+` | Destroy first, then create (the default). There is a gap. |
| `+/-` | Create first, then destroy (`create_before_destroy = true`). No gap. |

Always scan a plan for these two symbols. An in-place `~` is usually safe. A replace can lose data (databases, disks) or cause downtime (load balancers, instances).

---

## 3. `create_before_destroy`: zero-downtime replacements

```hcl
resource "terraform_data" "service" {
  input            = var.app_version
  triggers_replace = [var.app_version]

  lifecycle {
    create_before_destroy = true
  }
}
```

- `triggers_replace` is a `terraform_data` argument: if its value changes, the resource is replaced.
- `create_before_destroy` flips the order to "new first, old second".

### 3.1 What can go wrong

1. **Name clashes.** If both old and new need the same unique name (a bucket, an instance template named `web`), the new one fails because the old one still holds the name. Fix: use `name_prefix`, or add `random_id` into the name.
2. **It spreads.** If A is `create_before_destroy` and B depends on A, Terraform forces B to be `create_before_destroy` too. You cannot opt out of this on B. This is a common surprise.
3. **Quota.** For a moment you need **double** capacity. A quota of 8 CPUs may block a replace that needs 8 + 8.
4. **It does not fix everything.** The new thing must be healthy before traffic moves. Terraform only knows "the API returned success".

### 3.2 The classic GCP pattern

```hcl
resource "google_compute_instance_template" "web" {
  name_prefix = "web-"          # GCP adds a unique suffix
  # ...

  lifecycle {
    create_before_destroy = true
  }
}
```

Instance templates are immutable. Any change forces a replace. With `name_prefix` and `create_before_destroy`, the new template exists, the group is pointed at it, and only then is the old one removed. Module 13 builds on this.

---

## 4. `prevent_destroy`: a seatbelt

```hcl
resource "terraform_data" "precious" {
  count = var.protect_precious ? 1 : 0
  input = "do not delete me"

  lifecycle {
    prevent_destroy = true
  }
}
```

If a plan would destroy this resource, Terraform stops with an error:

```text
Error: Instance cannot be destroyed
  Resource terraform_data.precious has lifecycle.prevent_destroy set,
  but the plan calls for this resource to be destroyed.
```

**What it does NOT protect against** (very important, interviewers love this):

| Situation | Protected? |
|---|---|
| `terraform destroy` | Yes, errors |
| Replace (`-/+`) | Yes, a replace includes a destroy |
| You **delete the whole resource block** from code | **No.** The resource is no longer in config, so the rule is gone with it. The plan just shows a destroy. |
| Someone deletes it in the cloud console | No. Terraform only controls its own actions. |
| `removed` block with `destroy = true` | No, same reason as deleting the block. |

So it is a seatbelt against accidents, not a vault. The real protection for databases and buckets is layered:

1. `prevent_destroy` in code.
2. Provider-level safety flags (`deletion_protection = true` on `google_sql_database_instance`, `google_container_cluster`, and others; check the docs for each resource). These are enforced by **GCP**, so even a console delete is blocked.
3. Backups, retention policies, and PR review on any plan that contains a destroy.

> Another trap: `prevent_destroy` cannot take a variable. It must be a literal `true` or `false`. That is why the example uses `count` to turn the whole resource on or off.

---

## 5. `ignore_changes`: let someone else own an attribute

```hcl
resource "terraform_data" "ignore_demo" {
  input = {
    owner = "platform"
    notes = "initial"
  }

  lifecycle {
    ignore_changes = [input]
  }
}
```

Terraform will still create the resource with the values in code, but afterwards it **ignores differences** in `input`.

Common real uses:

| Use | Example |
|---|---|
| An autoscaler owns the number | `ignore_changes = [desired_count]` |
| A deploy pipeline owns the image | `ignore_changes = [template[0].containers[0].image]` on Cloud Run |
| Cloud adds labels automatically | `ignore_changes = [labels["goog-managed"]]` |
| A password is rotated outside | `ignore_changes = [password]` |

Rules:

- Use the narrowest path you can. `ignore_changes = all` turns the resource into "create once, never manage". Avoid it.
- It hides **drift on purpose**. Write a comment saying who owns the attribute now.
- It cannot be set dynamically. Like `prevent_destroy`, the list must be written literally.
- In-place edits are ignored, but a **forced replacement** caused by a different argument still happens, and the new object takes values from code (the ignored value is lost).

---

## 6. `replace_triggered_by`

```hcl
resource "terraform_data" "release" {
  input = "release"

  lifecycle {
    replace_triggered_by = [terraform_data.service]
  }
}
```

Meaning: whenever `terraform_data.service` is **replaced** (or, if you reference an attribute, whenever that attribute changes), also replace `release`.

Use it when B does not reference A but must be rebuilt after A changes, for example a VM that must reboot with a new config blob. You can also point at an attribute: `replace_triggered_by = [google_compute_instance_template.web.id]`.

Notes:

- It only accepts references to resources or their attributes, not arbitrary expressions.
- For plain values (like a version string) route them through `terraform_data` with `triggers_replace`, as above.

---

## 7. Guarding your assumptions: preconditions, postconditions and checks

```hcl
resource "local_file" "checked" {
  filename = "${path.module}/out/checked.txt"
  content  = "port is ${var.port}"

  lifecycle {
    precondition {
      condition     = var.port >= 1024 && var.port <= 65535
      error_message = "port must be between 1024 and 65535."
    }

    postcondition {
      condition     = self.content != ""
      error_message = "The file content must not be empty."
    }
  }
}

check "port_is_not_privileged" {
  assert {
    condition     = var.port > 1023
    error_message = "Ports below 1024 need root on most systems."
  }
}
```

| Feature | When it runs | If it fails | Good for |
|---|---|---|---|
| Variable `validation` | At plan, before anything | Error | Checking one input in isolation |
| `precondition` | Before the resource is planned/changed | Error, resource not touched | Assumptions across several things ("the subnet is in the same region as the VM") |
| `postcondition` | After the resource exists | Error, and anything depending on it stops | Verifying what the provider returned (`self.`) |
| `check` block | At the end of plan/apply | **Warning only** | Ongoing health ("the endpoint answers 200") |

Why postconditions matter: dependants of the resource wait until the postcondition passes, so a bad result never flows downstream.

A `check` can contain a scoped `data` source, which makes it a built-in health probe:

```hcl
check "site_is_up" {
  data "http" "probe" {
    url = "https://example.com"
  }
  assert {
    condition     = data.http.probe.status_code == 200
    error_message = "Site did not return 200."
  }
}
```

(This needs the `http` provider. It is shown for reading only and is not in the folder code.) A failing check never blocks an apply, so use `precondition` if you need a hard stop.

---

## 8. Forcing and limiting: `-replace` and `-target`

### 8.1 `-replace` (the modern taint)

```bash
terraform plan  -replace=terraform_data.service
terraform apply -replace=terraform_data.service
```

- It forces one resource to be rebuilt in the next plan. You can **see the plan first**.
- The old `terraform taint` changed state immediately and was easy to forget. Prefer `-replace`.
- Use it when a resource is unhealthy but the provider thinks it is fine.

### 8.2 `-target` (use with great care)

```bash
terraform apply -target=module.network
```

`-target` makes Terraform plan only that resource and what it depends on. Terraform itself warns you about this. Why it is risky:

| Risk | Result |
|---|---|
| Skips the rest of the graph | State and code drift apart without you noticing |
| Dependants are not updated | A resource may point at something that changed |
| Habit | Teams start using it daily to "go faster" and plans stop being trustworthy |

Fair uses: recovering from a broken apply, creating a resource that others' `for_each` keys depend on (a known-after-apply problem), or an incident. After any targeted apply, run a **full plan** to confirm no diff remains.

---

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| Implicit dependency | Self-documenting, precise, free | Needs a real attribute to reference | Almost always |
| `depends_on` on a resource | Fixes hidden links | Defers data sources, noisier plans | IAM/API-enable ordering that nothing references |
| `depends_on` on a module | Quick | Very broad, causes churn | Almost never. Use an output instead |
| `create_before_destroy` | No downtime | Name clashes, double quota, spreads upstream | Load balancers, templates, certificates, DNS targets |
| Destroy-then-create (default) | Simple, no clashes | Gap in service | Dev/test, or when two copies cannot coexist |
| `prevent_destroy` | Stops accidents in CI | Gone if the block is deleted | Stateful resources, plus provider deletion protection |
| `ignore_changes` | Peace with other owners | Hides drift | An autoscaler or pipeline truly owns the field |
| `-target` | Fast recovery | Dangerous habit | Incidents only, followed by a full plan |

### Failure modes and blast radius

- **Silent replace.** A rename of a `name`-like argument forces replace. Defence: review every `-/+`/`+/-` in CI output, and use `prevent_destroy` + provider deletion protection on stateful resources.
- **CBD name clash mid-apply.** Half the apply succeeds, then fails on the clash. The state is partial. Defence: `name_prefix` or random suffixes.
- **Postcondition on a flaky read.** An eventually consistent API can fail a postcondition that would pass a minute later. Prefer `check` for things that need time.
- **`ignore_changes` forgotten.** The field is no longer managed, and nobody remembers why. Defence: comment with the owner.

### Limits to remember

- `prevent_destroy`, `ignore_changes`, `create_before_destroy` take **literal** values (no variables). Use `count`/`for_each` or separate resources to vary them.
- Lifecycle settings cannot be set from inside a module caller. The module author decides, which is a real design point for module 05.
- `check` blocks need Terraform 1.5+, pre/postconditions 1.2+, `removed` blocks 1.7+. Check the docs for the version you run.

### Security

Preconditions are a cheap policy layer: "this bucket must not be public", "region must be in the allow-list". They are not a substitute for policy-as-code (module 17) because a module author can remove them, but they catch mistakes early.

### Cost

`create_before_destroy` briefly doubles a resource. For big VMs, GPUs or reserved IPs, that is real money and real quota.

### Anti-patterns

- `depends_on = [module.x]` everywhere "to be safe".
- `ignore_changes = all`.
- Relying on `prevent_destroy` alone for a production database.
- Running `-target` as a normal workflow.
- Using `check` where a hard failure is needed.

### What big teams do

They treat **destroy and replace in a plan as a review gate**: CI parses `terraform show -json` and requires an extra approval if any resource has the action `delete`. Stateful resources get provider deletion protection and `prevent_destroy`. Hidden dependencies are turned into outputs wherever possible. (Modules 17 and 18 show the CI side.)

---

## 🧪 Hands-on

All local, all free. Work in this folder.

### Step 1: init and plan

```bash
cd 07-lifecycle-dependencies-and-safe-changes
terraform init
terraform plan
```

✅ You should see a plan to add about 7 resources and **no** `terraform_data.precious` (the default `protect_precious` is `false`). Because `port` defaults to 8080, no warnings.

### Step 2: apply

```bash
terraform apply
```

Type `yes`.

✅ You should see `Apply complete!` and an `out/` folder with `config.txt`, `after-config.txt` and `checked.txt`.

**What just happened?** `random_pet` ran first because `config` referenced it. `after_config` waited because of `depends_on`.

### Step 3: trigger a zero-downtime replace

```bash
terraform plan -var app_version=2.0.0
```

✅ You should see `terraform_data.service must be replaced` with the symbol `+/-` (create first), and `terraform_data.release must be replaced, due to changes in replace_triggered_by`.

**What just happened?** Changing the version changed `triggers_replace`, which replaced `service`. `release` listed `service` in `replace_triggered_by`, so it followed.

### Step 4: use `-replace`

```bash
terraform plan -replace=local_file.config
```

✅ You should see `local_file.config will be replaced, as requested`.

### Step 5: see the check warning

```bash
terraform plan -var port=80
```

✅ You should see an **error** from the precondition: `port must be between 1024 and 65535.` The apply stops before touching the file.

To see the `check` warning on its own, temporarily change the precondition in `main.tf` to `var.port >= 1`, run the same command again, and you get `Warning: Check block assertion failed` while the plan still succeeds. Change it back afterwards.

### Step 6: prevent_destroy

```bash
terraform apply -var protect_precious=true
terraform plan -var protect_precious=false
```

✅ The first command creates `terraform_data.precious`. The second shows that **removing it from config** (count goes to 0) makes Terraform **plan to destroy it**, and since the block is still present with `prevent_destroy = true` the plan fails with `Instance cannot be destroyed`.

Now delete the whole `resource "terraform_data" "precious"` block and plan again: the destroy is planned and allowed. That is the weakness described in section 4.

---

## 🧹 Clean up

Re-add the block if you removed it, or just run:

```bash
terraform destroy -var protect_precious=false
```

If it complains about `prevent_destroy`, edit `lifecycle { prevent_destroy = false }` in `main.tf` temporarily, apply, and then destroy. Finally remove local files:

```bash
rm -rf out .terraform .terraform.lock.hcl terraform.tfstate*
```

---

## ⚠️ Common mistakes

| Mistake | Fix |
|---|---|
| `depends_on` on a whole module | Depend on one resource or an output |
| Expecting `prevent_destroy` to stop block deletion | Add provider deletion protection |
| CBD with fixed names | `name_prefix` or random suffix |
| Putting a variable in `prevent_destroy` | Use `count` to switch the resource |
| `-target` then forgetting a full plan | Always follow with a full `plan` |
| `ignore_changes = all` | List only the attributes someone else owns |
| Using `check` for a must-pass rule | Use `precondition` |
| Assuming `taint` is current | Use `-replace` |

---

## ✅ Check yourself

**1. A plan shows `-/+` on a load balancer. What does it mean and how would you make it safer?**
<details><summary>Answer</summary>
Destroy first, then create, so there is a gap. Add `create_before_destroy = true`, make names unique (`name_prefix`), and check quota for the overlap.
</details>

**2. Why can `depends_on` make a plan worse?**
<details><summary>Answer</summary>
It forces data sources to wait until apply when dependencies have pending changes, so many values become "known after apply", and a module-level dependency makes everything inside the module a dependency.
</details>

**3. You delete a resource block that had `prevent_destroy = true`. What happens?**
<details><summary>Answer</summary>
The plan destroys it. The rule lived inside the block, so it is gone. Use provider deletion protection and review gates for real safety.
</details>

**4. When would you choose `precondition` over variable validation?**
<details><summary>Answer</summary>
When the rule involves more than one value or a value Terraform only learns from other resources or data sources, for example "subnet region equals instance region".
</details>

**5. (Architect) How would you stop destroys of stateful resources reaching production through a PR?**
<details><summary>Answer</summary>
Layers: `prevent_destroy`, provider deletion protection, and a CI check that reads `terraform show -json plan` for `delete` actions on protected types and requires a named approver. Plus backups and retention.
</details>

**6. (Architect) Teams keep using `-target` to ship faster. What do you do?**
<details><summary>Answer</summary>
Treat it as a symptom. Split the giant state (module 19) so a normal apply is fast, add refresh controls, and make a full plan in CI the only path to production. Keep `-target` for break-glass with an audit note.
</details>

---

## 🎤 Interview questions

<details><summary>1. Implicit vs explicit dependency?</summary>
Implicit comes from references and is free and precise. Explicit is `depends_on` for links Terraform cannot see. Prefer implicit.
</details>

<details><summary>2. What does create_before_destroy do and what are its pitfalls?</summary>
It builds the replacement before removing the old one. Pitfalls: name clashes, quota overlap, it propagates to dependencies, and it does not wait for real health.
</details>

<details><summary>3. Difference between precondition, postcondition and check?</summary>
Pre runs before and blocks. Post runs after and blocks dependants. Check is non-blocking and for continuous assertions, can contain its own data source.
</details>

<details><summary>4. taint vs -replace?</summary>
Taint edited state immediately. `-replace` is applied in a single plan you can review, so it is safer and preferred.
</details>

<details><summary>5. Why is ignore_changes risky?</summary>
It hides drift. Use a narrow path and document the owner.
</details>

<details><summary>6. Why is -target discouraged?</summary>
It plans a partial graph, so state and config can silently diverge. Follow it with a full plan; use only for recovery.
</details>

---

## 📚 Official docs

- [Resource lifecycle meta-arguments](https://developer.hashicorp.com/terraform/language/meta-arguments#lifecycle)
- [Custom conditions (precondition, postcondition)](https://developer.hashicorp.com/terraform/language/expressions/custom-conditions)
- [check blocks](https://developer.hashicorp.com/terraform/language/block/check)
- [depends_on](https://developer.hashicorp.com/terraform/language/meta-arguments/depends_on)
- [Resource targeting](https://developer.hashicorp.com/terraform/cli/commands/plan#resource-targeting)
- [terraform_data](https://developer.hashicorp.com/terraform/language/resources/terraform-data)

---

**Previous:** [06 - Complex types, for_each and dynamic blocks](../06-complex-types-for-each-and-dynamic-blocks/Readme.md)  |  **Next:** [08 - Advanced providers, aliases and auth](../08-advanced-providers-aliases-and-auth/Readme.md)
