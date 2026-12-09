# Dependencies and Lifecycle  🏗️

## 🧠 The big idea (real-world analogy)

Think of **building a house**. You cannot put up the roof before the walls, and you cannot build the walls before the foundation. That order is the **dependency chain**. Some things have an order the builder can *see* (the roof sits on the walls). Other orders are only in the owner's head ("paint only after the electricians leave"). And some parts come with special rules: "build the new door before knocking down the old one", "never demolish the main beam", "ignore it if a neighbour moves the mailbox".

| Analogy | Terraform term |
|---|---|
| Roof sits on the walls (visible link) | **Implicit dependency** (one resource uses another's value) |
| "Paint after electricians leave" (invisible link) | **Explicit dependency** (`depends_on`) |
| Build the new door first, then remove the old | **`create_before_destroy`** |
| "Never demolish the main beam" | **`prevent_destroy`** |
| "Ignore the mailbox if someone moves it" | **`ignore_changes`** |
| "If the foundation is redone, redo the walls too" | **`replace_triggered_by`** |
| Safety inspection before and after the work | **`precondition` / `postcondition`** |

> 💡 **Where the analogy breaks:** a builder works one step at a time. Terraform builds **independent** things at the same time, to be fast. It only waits when there is a dependency.

## 🤔 Why do we need this?

Real infrastructure has order and rules:

- A server cannot join a network that does not exist yet.
- Replacing a database in the wrong order can cause downtime or data loss.
- Someone (or another tool) changes a setting by hand, and Terraform keeps "fixing" it back, causing fights.
- Deleting a production database by mistake is a very bad day.

Dependencies and lifecycle rules give you control over order and safety.

## ⚡ In one minute

- Terraform builds a **dependency graph**. It creates things in the right order, and independent things in parallel.
- **Implicit** dependency: you reference another resource (`random_pet.name.id`). Terraform sees the link on its own. This is the normal way.
- **Explicit** dependency: `depends_on = [...]` when there is no visible reference but order still matters.
- The **`lifecycle`** block changes how Terraform creates, updates or destroys one resource.
- Useful lifecycle settings: `create_before_destroy`, `prevent_destroy`, `ignore_changes`, `replace_triggered_by`, `precondition`, `postcondition`.
- Destroy runs in the **reverse** order of create.

## 🧱 What you will build

```text
random_pet.name --> local_file.config --> local_file.after_config   (implicit, then explicit)

local_file.cbd           (create_before_destroy)
terraform_data.ignore_demo   (ignore_changes)
terraform_data.version_marker --> terraform_data.release   (replace_triggered_by)
local_file.checked       (precondition and postcondition)
```

All free and offline.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **dependency graph** | The map of "who must come before whom" |
| **implicit dependency** | An order Terraform finds by seeing a reference |
| **explicit dependency** | An order you force with `depends_on` |
| **lifecycle** | A block of rules for how a resource is created, changed or destroyed |
| **replace** | Destroy a resource and create it again (shown as `-/+` in a plan) |
| **drift** | When the real thing is changed outside Terraform |

## 🛠️ Before you start

- Terraform installed (`terraform version`).
- You know resources, variables, outputs, `count` and `for_each` (modules 04 to 09).
- Cost: **free**. Providers: `local` and `random`, plus built-in `terraform_data`. Everything stays on your laptop.

---

# Implicit dependencies

```hcl
resource "random_pet" "name" {
  length = 2
}

resource "local_file" "config" {
  filename = "${path.module}/out/config.txt"
  content  = "app: ${random_pet.name.id}\nport: ${var.port}\n"
}
```

- `local_file.config` reads `random_pet.name.id`. That reference is the link.
- So Terraform makes the pet **first**, then the file. You did not have to say so.
- On destroy, the order flips. The file is removed first, then the pet.

This is how most dependencies work. Prefer it, because it is automatic and always correct.

# Explicit dependencies: `depends_on`

```hcl
resource "local_file" "after_config" {
  filename   = "${path.module}/out/after-config.txt"
  content    = "I am created after config.txt"
  depends_on = [local_file.config]
}
```

- This file uses nothing from `local_file.config`. Terraform sees no link.
- `depends_on` adds the link by hand: "wait for `config` first".
- Use it **only** when the order matters but nothing in the code shows it. A real example: a server needs a permission to be granted first, but the server's code never mentions the permission.
- It is a last resort. Overusing it makes plans slower and hides the real reasons for the order.

You can see the whole graph:

```bash
terraform graph
```

It prints a text description of the dependency graph (in a format called DOT).

---

# The `lifecycle` block

Every resource may have one `lifecycle { ... }` block. It changes how Terraform treats that one resource.

## `create_before_destroy`

```hcl
resource "local_file" "cbd" {
  filename = "${path.module}/out/cbd.txt"
  content  = "version ${var.app_version}"

  lifecycle {
    create_before_destroy = true
  }
}
```

- Normally, when a change forces a **replace**, Terraform destroys the old one, then creates the new one. There is a gap.
- With `create_before_destroy = true`, it creates the **new one first**, then destroys the old. No gap.
- Use it where downtime hurts (for example a server behind a load balancer).
- Careful: for a short time both exist. If they must have unique names, that can collide.

## `prevent_destroy`

```hcl
resource "terraform_data" "precious" {
  input = "do not delete me"

  lifecycle {
    prevent_destroy = true
  }
}
```

- If any plan would destroy this resource, Terraform **stops with an error**.
- A safety net for databases, buckets with data, and similar.
- It is commented out in our `main.tf` so you can still run `destroy` and clean up. Uncomment it to try it.
- It is not a perfect shield. If you delete the whole resource block from the code, there is nothing left to protect it. It guards against accidents, not determined people.

## `ignore_changes`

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

- Tells Terraform: "if this attribute differs from the code, do not try to fix it".
- Handy when another system or a person legitimately edits a field (for example, autoscaling changes a server count).
- Here we ignore all of `input`. Changing the code later will not cause an update.
- List only what you must. `ignore_changes = all` is possible but hides a lot.

## `replace_triggered_by`

```hcl
resource "terraform_data" "version_marker" {
  input = var.app_version
}

resource "terraform_data" "release" {
  input = "release"

  lifecycle {
    replace_triggered_by = [terraform_data.version_marker]
  }
}
```

- When `version_marker` changes, `release` is **replaced**, even though its own settings did not change.
- Use it to say: "if that thing is rebuilt, rebuild this one too".

## `precondition` and `postcondition`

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
```

- A **precondition** is checked **before** the resource is made. If false, Terraform stops with your `error_message`.
- A **postcondition** is checked **after**. Use `self` to look at the resource's own result.
- This is a way to put sanity checks right next to the thing they protect.

## Quick table

| Rule | What it does | Use it when |
|---|---|---|
| `create_before_destroy` | New first, then remove old | Downtime must be avoided |
| `prevent_destroy` | Errors on any destroy plan | Protecting data |
| `ignore_changes` | Leave listed attributes alone | Another system edits them |
| `replace_triggered_by` | Rebuild when another thing changes | Linked rebuilds |
| `precondition` | Check inputs before building | Catch bad input early |
| `postcondition` | Check result after building | Verify what was made |

---

## 🧪 Hands-on

1. Go into the folder:

   ```bash
   cd terraform-tutorial/10-dependencies-and-lifecycle
   ```

2. Initialise:

   ```bash
   terraform init
   ```

   ✅ You should see `Terraform has been successfully initialized!`

3. Plan:

   ```bash
   terraform plan
   ```

   ✅ You should see a plan to add the pet, the files and the `terraform_data` items (8 to add in total with the default settings).

4. Apply:

   ```bash
   terraform apply
   ```

   Type `yes`.

   ✅ You should see `Apply complete!` and in the log, `random_pet.name` and `terraform_data.version_marker` created **before** the things that depend on them. `after_config` is created after `config`.

5. Look at the graph and the files:

   ```bash
   terraform graph
   ls out
   ```

   ✅ You should see the DOT text, and the files `config.txt`, `after-config.txt`, `cbd.txt`, `checked.txt`.

6. Trigger `replace_triggered_by` and `create_before_destroy` by changing the version:

   ```bash
   terraform apply -var="app_version=2.0.0"
   ```

   ✅ You should see `terraform_data.release` marked `# forced replacement` / `must be replaced` (plan symbol `-/+`) and `terraform_data.version_marker` updated. For `local_file.cbd`, the replacement shows `+/-` (create first, destroy second), instead of `-/+`.

7. Trigger the precondition with a bad port:

   ```bash
   terraform apply -var="port=80"
   ```

   ✅ You should see `Error: Resource precondition failed` and your message `port must be between 1024 and 65535.` Nothing is changed.

8. Try `prevent_destroy`. Open `main.tf`, uncomment the `terraform_data.precious` block, then run:

   ```bash
   terraform apply
   terraform destroy
   ```

   ✅ You should see `Error: Instance cannot be destroyed` for `terraform_data.precious`. Now comment the block out again (or set `prevent_destroy = false`), run `terraform apply`, so state matches the code, and move on to cleanup.

**What just happened?** Terraform built a graph from the references in your code, then built things in a safe order. Your `depends_on` added one extra link. The lifecycle rules then changed the behaviour for specific resources: one was replaced in a safer order, one was rebuilt because another changed, one refused bad input, and one refused to be destroyed. Same tool, same code, extra safety.

## 🧹 Clean up

Make sure `terraform_data.precious` is commented out or has `prevent_destroy = false`. Then:

```bash
terraform destroy
```

Type `yes`. ✅ You should see `Destroy complete!` and the files in `out/` removed. Terraform removes things in reverse order. You can delete the empty `out/` folder by hand. It is in `.gitignore`.

## ⚠️ Common mistakes

- **Using `depends_on` everywhere.** It is slow and hides real links. Reference values instead.
- **Thinking `prevent_destroy` protects against everything.** Deleting the resource block from code, or removing it from state, bypasses it.
- **Forgetting to turn off `prevent_destroy` before cleanup.** `destroy` then fails.
- **Using `ignore_changes` too widely.** You may stop noticing real drift.
- **Using `create_before_destroy` on things with unique names.** The old and new may clash during the swap.
- **Putting a precondition that needs data not known until apply.** Keep checks simple and based on inputs.
- **Expecting a fixed order for independent resources.** If there is no link, order is not guaranteed.

## ✅ Check yourself

1. What is the difference between an implicit and an explicit dependency?
2. In what order does Terraform destroy resources, compared to create?
3. What does `create_before_destroy = true` change?
4. When would you use `ignore_changes`?
5. What is the difference between a precondition and a postcondition?
6. Name one way `prevent_destroy` can be bypassed.

<details>
<summary>Answers</summary>

1. Implicit: Terraform finds the link because one resource references another. Explicit: you add the link yourself with `depends_on`.
2. The reverse order. Things that depend on others are removed first.
3. On a replace, the new resource is created first and the old one is removed afterwards, so there is no gap.
4. When another system or a person legitimately changes an attribute, and you do not want Terraform to undo it.
5. A precondition runs before the resource is made and checks inputs. A postcondition runs after and checks the result, using `self`.
6. Removing the whole resource block from the code (then a plan no longer contains a protected resource), or removing it from state.

</details>

## 📚 Official docs

- [Resource behavior and dependencies](https://developer.hashicorp.com/terraform/language/resources/behavior)
- [The `depends_on` meta-argument](https://developer.hashicorp.com/terraform/language/meta-arguments/depends_on)
- [The `lifecycle` meta-argument](https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle)
- [Custom conditions (precondition and postcondition)](https://developer.hashicorp.com/terraform/language/expressions/custom-conditions)
- [`terraform graph`](https://developer.hashicorp.com/terraform/cli/commands/graph)
- [`terraform_data` resource](https://developer.hashicorp.com/terraform/language/resources/terraform-data)

**Next:** [11 – State explained](../11-state-explained/Readme.md)
