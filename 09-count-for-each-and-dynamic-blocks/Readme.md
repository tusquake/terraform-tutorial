# count, for_each and Dynamic Blocks  🏗️

## 🧠 The big idea (real-world analogy)

Think of a **stamp** and an **order form**. If you need three identical badges, you press the same stamp three times (`count`). If you need one badge per guest on a guest list, with each guest's own name on it, you go down the list (`for_each`). And if a form has a "list your allowed days" section where you tick a different number of boxes each time, the number of lines on the form changes with your answers (`dynamic` block).

| Analogy | Terraform term |
|---|---|
| Pressing the stamp N times | **`count`** |
| One badge per name on the guest list | **`for_each`** |
| Which stamp press this is (0, 1, 2) | **`count.index`** |
| The guest's name on the list | **`each.key` / `each.value`** |
| A form section with a variable number of lines | **`dynamic` block** |

> 💡 **Where the analogy breaks:** if you remove a guest from the middle of a paper list, nothing else on the list moves. With `count`, removing an item from the middle *does* shift the numbers of everything after it. That is the biggest trap, and it is why `for_each` is usually safer.

## 🤔 Why do we need this?

Without these tools you copy and paste:

- Three servers means three nearly identical `resource` blocks. A change means editing all three.
- You cannot easily say "create this only in production".
- A firewall with ten rules needs ten hand-written nested blocks.

With them, you describe the pattern once and let the data decide how many copies to make.

## ⚡ In one minute

- **`count = N`** makes N copies. Each is addressed by a number: `resource.name[0]`.
- **`count = condition ? 1 : 0`** is the classic **on/off switch** for a resource.
- **`for_each = map or set`** makes one copy per item. Each is addressed by its key: `resource.name["alpha"]`.
- Prefer **`for_each`** when items have names. Use **`count`** for plain "N identical things" or on/off.
- You cannot use `count` and `for_each` on the same resource.
- A **`dynamic` block** repeats a *nested block* inside one resource, based on a list or map.

## 🧱 What you will build

Files only, so it is free and offline:

```text
out/
  counted-0.txt, counted-1.txt, counted-2.txt   (count = 3)
  extra.txt                                      (count on/off switch, off by default)
  alpha.txt, beta.txt, gamma.txt                 (for_each over a map)
  bundle.zip                                     (dynamic "source" blocks)
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **`count.index`** | The number of the current copy, starting at 0 |
| **`each.key` / `each.value`** | The key and value of the current item in `for_each` |
| **nested block** | A block inside a resource, like `source { ... }` |
| **`dynamic` block** | A block that writes repeated nested blocks for you |
| **instance** | One copy made by `count` or `for_each` |

## 🛠️ Before you start

- Terraform installed (`terraform version`).
- You know variables, locals, `for` expressions and conditionals (modules 05, 06, 08).
- Cost: **free**. Providers used: `local` (writes files) and `archive` (makes a zip). Everything stays on your laptop. `terraform init` needs internet once, to download the providers.

---

# `count`

```hcl
resource "local_file" "counted" {
  count    = 3
  filename = "${path.module}/out/counted-${count.index}.txt"
  content  = "I am copy number ${count.index}"
}
```

- `count = 3` means "make three of this resource".
- `count.index` is `0`, then `1`, then `2`. We use it to give each file a different name. Without it, all three would try to write the same file.
- The copies are addressed as `local_file.counted[0]`, `local_file.counted[1]`, `local_file.counted[2]`.
- To collect all of them, use a splat: `local_file.counted[*].filename`.

## `count` as an on/off switch

```hcl
variable "create_extra" {
  type    = bool
  default = false
}

resource "local_file" "extra" {
  count    = var.create_extra ? 1 : 0
  filename = "${path.module}/out/extra.txt"
  content  = "I only exist when create_extra is true"
}
```

- If `create_extra` is `false`, `count` is `0`, so **nothing** is created.
- If it is `true`, `count` is `1`, so one copy exists.
- Because the resource is now a list, reading it needs an index or a length check: `length(local_file.extra) > 0`.

## The `count` trap

Imagine `count` over a list of three names: `["a", "b", "c"]`. The copies are `[0]=a`, `[1]=b`, `[2]=c`. Now you remove `"a"`:

```text
before:  [0]=a  [1]=b  [2]=c
after:   [0]=b  [1]=c
```

Terraform thinks: "`[0]` changed from a to b, `[1]` changed from b to c, and `[2]` is gone". It may **destroy and recreate** real things you only wanted to leave alone. Names are far safer than positions, so use `for_each` whenever items have an identity.

---

# `for_each`

```hcl
variable "files" {
  type = map(string)
  default = {
    "alpha.txt" = "I am alpha"
    "beta.txt"  = "I am beta"
    "gamma.txt" = "I am gamma"
  }
}

resource "local_file" "each" {
  for_each = var.files
  filename = "${path.module}/out/${each.key}"
  content  = each.value
}
```

- `for_each = var.files` makes one file per entry in the map.
- `each.key` is the map key (`"alpha.txt"`). `each.value` is its value (`"I am alpha"`).
- Copies are addressed by key: `local_file.each["alpha.txt"]`.
- Remove `"beta.txt"` from the map and only that file is destroyed. The others are not touched. That is why it is safer than `count`.

## What can `for_each` loop over?

- A **map** (key and value).
- A **set** of strings. Use `toset(["a","b"])`. Here `each.key` and `each.value` are the same.
- Not a plain list. Convert it with `toset(...)` first.

> 💡 **Plain English:** a *set* is a list with no order and no duplicates.

The keys must be known **before** apply. You cannot use something like a random ID that only exists after the resource is built.

## Collecting results from `for_each`

```hcl
output "each_files" {
  value = { for k, f in local_file.each : k => f.filename }
}
```

A `for_each` resource is a **map** of instances, so we loop over it with a `for` expression (from module 08).

## count or for_each?

| Situation | Choose |
|---|---|
| Turn a resource on or off | `count` (0 or 1) |
| N identical, interchangeable things | `count` |
| Each item has a name or identity | `for_each` |
| Items may be added or removed from the middle later | `for_each` |

---

# `dynamic` blocks

Some resources have **nested blocks**. A nested block is a block *inside* a resource. A firewall has many `allow { ... }` blocks. A zip file has many `source { ... }` blocks. If the number changes with your data, you do not want to type them by hand.

Here is what we want to avoid:

```hcl
data "archive_file" "bundle" {
  type        = "zip"
  output_path = "${path.module}/out/bundle.zip"

  source {
    filename = "readme.txt"
    content  = "Hello from the zip"
  }
  source {
    filename = "config.txt"
    content  = "mode=demo"
  }
}
```

The `dynamic` version:

```hcl
variable "bundle_parts" {
  type = list(object({
    filename = string
    content  = string
  }))
  default = [
    { filename = "readme.txt", content = "Hello from the zip" },
    { filename = "config.txt", content = "mode=demo" },
  ]
}

data "archive_file" "bundle" {
  type        = "zip"
  output_path = "${path.module}/out/bundle.zip"

  dynamic "source" {
    for_each = var.bundle_parts
    content {
      filename = source.value.filename
      content  = source.value.content
    }
  }
}
```

What each part does:

- `dynamic "source"` says: "write one `source` block for every item".
- `for_each = var.bundle_parts` is the list to loop over.
- `content { ... }` is the body of each generated block.
- Inside `content`, the current item is called `source.value` (it uses the **block's name**, not `each`). Use `source.key` for the index or key.

Add a third object to `bundle_parts` and you get a third file in the zip, with no other code change.

### When to use `dynamic`

- Use it when the **number of nested blocks varies** (firewall rules, ingress rules, labels in some resources).
- Do not use it for a fixed, small number of blocks. Plain blocks are easier to read.
- Do not nest dynamic blocks many levels deep. It gets hard to read quickly.

Later, in the GCP modules, you will use this exact pattern to generate many `allow` blocks for firewall rules.

---

## 🧪 Hands-on

1. Go into the folder:

   ```bash
   cd terraform-tutorial/09-count-for-each-and-dynamic-blocks
   ```

2. Initialise:

   ```bash
   terraform init
   ```

   ✅ You should see `Terraform has been successfully initialized!` (it downloads the `local` and `archive` providers).

3. Plan:

   ```bash
   terraform plan
   ```

   ✅ You should see `Plan: 6 to add, 0 to change, 0 to destroy.` That is 3 from `count` and 3 from `for_each`. The `extra` file is not listed, because `count` is 0. (The zip comes from a data source, so it is not counted.)

4. Apply:

   ```bash
   terraform apply
   ```

   Type `yes`.

   ✅ You should see `Apply complete! Resources: 6 added` and outputs for `counted_files`, `each_files`, `extra_created = false` and `bundle_size_bytes`.

5. Look at the files:

   ```bash
   ls out
   unzip -l out/bundle.zip
   ```

   ✅ You should see `counted-0.txt`, `counted-1.txt`, `counted-2.txt`, `alpha.txt`, `beta.txt`, `gamma.txt`, `bundle.zip`. The zip lists `readme.txt` and `config.txt`.

6. Flip the on/off switch:

   ```bash
   terraform apply -var="create_extra=true"
   ```

   ✅ You should see `Plan: 1 to add` and `extra_created = true`. `out/extra.txt` now exists.

7. See how instances are addressed:

   ```bash
   terraform state list
   ```

   ✅ You should see addresses like `local_file.counted[0]`, `local_file.each["alpha.txt"]`, and `local_file.extra[0]`.

8. Remove one item from `for_each` and watch only that one go. Run:

   ```bash
   terraform apply -var='files={"alpha.txt":"I am alpha","gamma.txt":"I am gamma"}'
   ```

   ✅ You should see `Plan: 0 to add, 0 to change, 1 to destroy.` Only `beta.txt` is destroyed.

9. Add a third zip part:

   ```bash
   terraform apply -var='bundle_parts=[{filename="a.txt",content="A"},{filename="b.txt",content="B"},{filename="c.txt",content="C"}]'
   ```

   Then `unzip -l out/bundle.zip`.

   ✅ You should see three files in the zip: `a.txt`, `b.txt`, `c.txt`.

**What just happened?** Terraform made several copies of one resource from a single block. `count` numbered them, `for_each` named them, and the `dynamic` block generated nested blocks from a list. When you removed `beta.txt`, Terraform could target exactly that one, because instances are tracked by key. With `count`, the same removal could have shifted every item after it.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`. ✅ You should see all remaining resources destroyed. The `out/` folder is emptied of managed files. You can then delete the empty `out/` folder by hand. It is already in `.gitignore`.

## ⚠️ Common mistakes

- **Using `count` for named items.** Removing from the middle shifts numbers and may recreate things. Use `for_each`.
- **Using both `count` and `for_each` on one resource.** Not allowed.
- **Passing a plain list to `for_each`.** Wrap it with `toset(...)` or use a map.
- **Keys that are only known after apply.** `for_each` keys must be known at plan time.
- **Forgetting the index when reading a counted resource.** `local_file.extra.filename` fails. Use `local_file.extra[0].filename`, or a splat.
- **Using `each.value` inside a `dynamic` block.** Inside it you use the block name, like `source.value`.
- **Overusing `dynamic`.** If you have two fixed blocks, write two blocks.

## ✅ Check yourself

1. How do you make a resource that is created only when a boolean variable is true?
2. How is the first copy of a `count = 3` resource addressed?
3. Why is `for_each` usually safer than `count` for named items?
4. What types can `for_each` loop over?
5. Inside `dynamic "source" { ... content { ... } }`, how do you read the current item?
6. When should you NOT use a dynamic block?

<details>
<summary>Answers</summary>

1. `count = var.enabled ? 1 : 0`.
2. `resource_type.name[0]`.
3. Copies are tracked by key, not by position. Removing one item only affects that item.
4. A map or a set of strings (use `toset()` to convert a list).
5. `source.value` (the block name, then `.value`). `source.key` gives the key or index.
6. When there is a small, fixed number of nested blocks. Plain blocks are easier to read.

</details>

## 📚 Official docs

- [The `count` meta-argument](https://developer.hashicorp.com/terraform/language/meta-arguments/count)
- [The `for_each` meta-argument](https://developer.hashicorp.com/terraform/language/meta-arguments/for_each)
- [Dynamic blocks](https://developer.hashicorp.com/terraform/language/expressions/dynamic-blocks)
- [`archive_file` data source](https://registry.terraform.io/providers/hashicorp/archive/latest/docs/data-sources/file)
- [`local_file` resource](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/file)

**Next:** [10 – Dependencies and lifecycle](../10-dependencies-and-lifecycle/Readme.md)
