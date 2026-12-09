# State Commands, Import and Moved  🏗️

## 🧠 The big idea (real-world analogy)

Back to the **library catalogue**. Sometimes the notebook needs careful fixes:

- A book is **relabelled** (new title on the spine). You update the notebook so it does not think it is a brand-new book.
- A book was **donated by a visitor**. It sits on a shelf but is not in the notebook. You add an entry for it.
- A book is **removed from the system** but you keep it on the shelf. You cross out the notebook entry only.

| Analogy | Terraform feature |
|---|---|
| Relabel a book in the notebook | **`moved` block** / `terraform state mv` |
| Add a donated book to the notebook | **`import` block** / `terraform import` |
| Cross out an entry, keep the book | **`terraform state rm`** |
| Reading the notebook | **`terraform state list` / `show`** |

> 💡 **Where the analogy breaks:** a librarian edits her notebook freely. With Terraform you should prefer **code-based** fixes (`moved`, `import` blocks). They can be reviewed in a pull request and replayed by teammates. Typed commands cannot.

## 🤔 Why do we need this?

- You **rename** a resource in code (say `old_name` to `greeting`). Terraform sees "old one gone, new one appeared" and plans to **destroy and recreate** it. For a database, that means lost data.
- A teammate created a bucket **by hand** in the console. You want Terraform to manage it **without** deleting and rebuilding it.
- You want Terraform to **stop managing** something, but leave the real thing alone.

These commands let you change the *notebook* without touching the *real thing*.

## ⚡ In one minute

- `terraform state list` shows what is tracked. `terraform state show ADDRESS` shows one item.
- **`moved` block**: "this resource used to be called X, now it is Y". No destroy, no rebuild.
- **`import` block**: "this real thing already exists, adopt it into state".
- **`terraform state rm`**: forget a resource but do **not** delete the real one.
- **`terraform state mv`**: the command-line version of `moved`.
- Always **run `terraform plan` after** any state change to check the result.

## 🧱 What you will build

A text file resource that you rename safely, then a random number that you import.

```text
local_file.old_name  ──moved──►  local_file.greeting     (same hello.txt, no rebuild)

random_integer.lucky  ◄──import──  (a number that "already exists": 42)
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| Address | The name Terraform uses for a resource, like `local_file.greeting` |
| Import | Adopt an existing real thing into state |
| Moved | Tell Terraform a resource changed its name or place |
| Orphan | A real thing that exists but is not in state |
| Refactor | Reorganise code without changing what it builds |

## 🛠️ Before you start

- Finish module 11.
- This module uses only `local` and `random`. **It is free**, no cloud account.
- Work inside `12-state-commands-import-and-moved`.

---

# Reading state

```bash
terraform state list
terraform state show local_file.old_name
```

- `list` prints one **address** per line. An address looks like `TYPE.NAME`, for example `local_file.old_name`.
- Resources inside a module look like `module.web.local_file.this`. Resources made with `count` look like `local_file.server[0]`.
- `show` prints all stored attributes of one resource.

---

# The `moved` block (preferred way to rename)

You rename a resource in code:

```hcl
resource "local_file" "greeting" {          # was "old_name"
  filename = "${path.module}/hello.txt"
  content  = "hello state\n"
}

moved {
  from = local_file.old_name
  to   = local_file.greeting
}
```

What each part does:

- The `resource` block uses the **new** name.
- `from` is the old address. `to` is the new address.
- On the next `plan`, Terraform sees the `moved` block, renames the entry **inside state**, then compares. The file is unchanged, so there is nothing to rebuild.

Without `moved`, the plan would say "destroy `old_name`, create `greeting`".

> 💡 Keep `moved` blocks for a while after the rename. People with older state still need them. They are safe to leave in code.

`moved` also works for moving a resource **into a module** and for changing `count` to `for_each`.

---

# The `import` block (adopt something that exists)

```hcl
resource "random_integer" "lucky" {
  min = 1
  max = 100
}

import {
  to = random_integer.lucky
  id = "42,1,100"
}
```

- `to` is the address in your code where the thing will live.
- `id` is how the **provider** finds the real thing. Every resource type has its own ID format. Here the `random_integer` ID is `result,min,max`, so the number is `42`.
- You must also write the matching `resource` block. Terraform will not invent it for you.

Where do you find the ID format? On the resource's registry page, in the **Import** section at the bottom.

> 💡 **Handy:** `terraform plan -generate-config-out=generated.tf` can write a draft `resource` block for you from an import block. Always review the draft before using it.

## The old way: `terraform import`

```bash
terraform import random_integer.lucky "42,1,100"
```

This does the same job straight away, with no review step. It still works, but the `import` block is better because it shows up in `plan` first.

---

# Forgetting a resource: `state rm`

```bash
terraform state rm local_file.greeting
```

- Removes it from state **only**. The real file stays.
- After this, Terraform thinks the file is not its business. If the `resource` block is still in code, the next `plan` wants to create it again.
- To stop managing something for good: run `state rm` **and** delete the block from code.

In newer Terraform you can also use a `removed` block in code:

```hcl
removed {
  from = local_file.greeting
  lifecycle {
    destroy = false
  }
}
```

`destroy = false` means "forget it, do not delete it".

---

# Moving with the command: `state mv`

```bash
terraform state mv local_file.old_name local_file.greeting
```

Same result as a `moved` block, but done once, on your machine only. Teammates and CI will not get it. Prefer the `moved` block.

---

# Which tool when?

| You want to... | Use |
|---|---|
| Rename a resource | `moved` block |
| Adopt an existing real thing | `import` block |
| Stop managing, keep the real thing | `removed` block or `state rm` |
| Look at what is tracked | `state list`, `state show` |

---

## 🧪 Hands-on

**1. Initialise and create the original resource.**

```bash
cd terraform-tutorial/12-state-commands-import-and-moved
terraform init
terraform apply
```

Type `yes`.

✅ You should see `Apply complete! Resources: 1 added.` and a `hello.txt` file.

**2. Check state.**

```bash
terraform state list
```

✅ You should see `local_file.old_name`.

**3. Rename WITHOUT a moved block, to see the danger.** Open `main.tf`. Change the first resource label from `old_name` to `greeting`. Do not add `moved` yet. Then:

```bash
terraform plan
```

✅ You should see `Plan: 1 to add, 0 to change, 1 to destroy`. Terraform wants to destroy `old_name` and create `greeting`.

> **What just happened?** The name is the identity. A new name looks like a different resource. For a database this would delete the data.

**4. Fix it with a moved block.** Add this to `main.tf`:

```hcl
moved {
  from = local_file.old_name
  to   = local_file.greeting
}
```

```bash
terraform plan
```

✅ You should see `local_file.old_name has moved to local_file.greeting` and `Plan: 0 to add, 0 to change, 0 to destroy`.

**5. Apply and confirm.**

```bash
terraform apply
terraform state list
```

✅ You should see `local_file.greeting` in the list. `hello.txt` was never rebuilt.

**6. Import a number.** Remove the `#` comment marks from the two blocks under "Step 3" in `main.tf` (the `random_integer` resource and the `import` block). Then:

```bash
terraform plan
```

✅ You should see `random_integer.lucky will be imported` and `result = 42`, ending with `1 to import`.

```bash
terraform apply
terraform state show random_integer.lucky
```

✅ You should see `result = 42`.

> **What just happened?** Terraform did not generate a random number. It adopted the value `42` that the ID told it about. Now `lucky` is managed like any other resource.

**7. Forget a resource without deleting it.**

```bash
terraform state rm local_file.greeting
ls hello.txt
terraform state list
```

✅ You should see `hello.txt` still on disk, and only `random_integer.lucky` in the state list.

**8. See what Terraform now wants.**

```bash
terraform plan
```

✅ You should see it wants to create `local_file.greeting` again, since the block is still in your code.

> **What just happened?** `state rm` only edits the notebook. The code still says the resource should exist, so Terraform tries to create it.

## 🧹 Clean up

```bash
terraform destroy
rm -f terraform.tfstate terraform.tfstate.backup hello.txt
```

✅ You should see `Destroy complete!`. Because the file was removed from state in step 7, delete `hello.txt` by hand (the `rm` above does that).

## ⚠️ Common mistakes

- **Renaming a resource without `moved`.** Terraform destroys and recreates it. Always run `plan` and read it.
- **Writing an `import` block with no matching `resource` block.** Terraform needs both.
- **Wrong ID format.** Each resource type has its own. Check the Import section on its registry page.
- **Using `state rm` and forgetting the code.** The next plan tries to create the thing again.
- **Running state commands on a teammate's shared state without telling them.** Others may be mid-apply. Remote state locking (module 14) helps.
- **Not running `plan` after a state change.** Always confirm it says no unwanted changes.

## ✅ Check yourself

1. Why does renaming a resource in code cause a destroy and create?
2. What does a `moved` block do to the real resource?
3. What two blocks do you need to import an existing thing?
4. What does `terraform state rm` delete: the real resource, the state entry, or both?
5. Why is an `import` block better than the `terraform import` command?
6. Where do you find the ID format a resource needs for import?

<details>
<summary>Answers</summary>

1. The resource address is its identity in state. A new name looks like a different resource.
2. Nothing. It only renames the entry in state, so no rebuild happens.
3. A matching `resource` block and an `import` block (with `to` and `id`).
4. Only the state entry. The real resource stays.
5. It appears in `plan` for review, works in CI, and teammates get it from the code.
6. At the bottom of the resource's page on registry.terraform.io, in the Import section.

</details>

## 📚 Official docs

- [terraform state commands](https://developer.hashicorp.com/terraform/cli/commands/state)
- [Refactoring with moved blocks](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring)
- [Import resources](https://developer.hashicorp.com/terraform/language/import)
- [The removed block](https://developer.hashicorp.com/terraform/language/resources/syntax#removing-resources)
- [random_integer resource](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/integer)

**Next:** [13 – Modules](../13-modules/Readme.md)
