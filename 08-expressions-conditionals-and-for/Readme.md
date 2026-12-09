# Expressions, Conditionals and For  🏗️

## 🧠 The big idea (real-world analogy)

Think of a **spreadsheet**. A cell can hold a plain number, but the real power is in the **formulas**: `=A1*3+1`, `=IF(B2="prod","big","small")`, or "take this column and make a new one with every name in capitals". Terraform has the same kind of formulas. They are called **expressions**.

| Analogy | Terraform term |
|---|---|
| A formula in a cell | **Expression** |
| `=IF(test, yes, no)` | **Conditional** `test ? yes : no` |
| "Fill down a new column from an old one" | **`for` expression** |
| Picking one column from a table | **Splat** `[*]` |
| A shared note cell like "Tax rate" | **Local value** |

> 💡 **Where the analogy breaks:** a spreadsheet recalculates live as you type. Terraform only calculates when you run `plan` or `apply`.

## 🤔 Why do we need this?

Without expressions, every value in your code would be a fixed, typed-in number or word:

- You would need two copies of your code, one for `dev` and one for `prod`, just to change a size.
- You could not turn a list of names into a list of server names without writing each by hand.
- A change in one place (for example, adding a fourth person) would mean editing many lines.

Expressions let one piece of code adapt to its inputs.

## ⚡ In one minute

- An **expression** is anything Terraform calculates: math, text with `${}`, function calls, references.
- A **conditional** picks between two values: `condition ? if_true : if_false`.
- A **`for` expression** builds a new list or map from an old one: `[for x in list : upper(x)]`.
- You can add `if` to a `for` to **filter**: `[for x in list : x if length(x) > 3]`.
- A **splat** `list[*].field` is a short way to collect one field from every item.
- `[...]` makes a **list**, `{...}` makes a **map**. The brackets of the `for` decide the result type.

## 🧱 What you will build

A folder that has no cloud and no files. It only calculates things and prints them as outputs, so you can see every expression's result. It uses one built-in resource, `terraform_data`, to store a small result.

```text
variables (environment, names, ports)
      |
      v
   locals (math, ?:, for, splat)
      |
      v
   outputs  (you read the results)
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **expression** | Any piece of code that Terraform calculates into a value |
| **conditional** | A choice written as `test ? a : b` |
| **list** | Ordered items: `["a", "b"]` |
| **map** | Key and value pairs: `{ web = 80 }` |
| **splat** | The `[*]` shortcut to pull one field from every item |
| **`terraform_data`** | A built-in resource that only keeps a value in state. Free and offline |

## 🛠️ Before you start

- Terraform installed (`terraform version`).
- You know variables, locals and outputs (modules 05 and 06).
- Cost: **free**. No providers need to be downloaded for this module, because `terraform_data` is built into Terraform.

---

# Basic expressions

```hcl
locals {
  base_cpu  = 2
  total_cpu = local.base_cpu * 3 + 1          # math: 7
  greeting  = "Hello, ${upper(var.environment)}!"  # text: Hello, DEV!
}
```

- Math works as you expect: `+ - * /` and `%` (remainder). Normal order of operations applies.
- Comparison gives `true` or `false`: `==  !=  <  >  <=  >=`.
- Logic: `&&` (and), `||` (or), `!` (not).
- `upper(...)` is a **function**. Terraform has many (module 16 covers them).

# Conditionals

```hcl
locals {
  is_prod       = var.environment == "prod"
  machine_size  = local.is_prod ? "large" : "small"
  replica_count = local.is_prod ? 5 : 1
}
```

Read `a ? b : c` as: "if `a` is true, use `b`, else use `c`".

- `var.environment == "prod"` is a yes/no test. Note the **two** equals signs. One `=` is for assigning.
- With `environment = "dev"`, `machine_size` is `"small"` and `replica_count` is `1`.
- Both choices must be the **same type**. Do not mix a number and a string.

A very common pattern is to use a conditional to switch something on or off. You will see it again with `count` in module 09.

# `for` expressions

A `for` expression loops over a list or map and builds a new one.

```hcl
variable "names" {
  default = ["asha", "bram", "chen", "dina"]
}

locals {
  upper_names  = [for n in var.names : upper(n)]
  long_names   = [for n in var.names : n if length(n) > 3]
  name_lengths = { for n in var.names : n => length(n) }
}
```

How to read each line:

- `[for n in var.names : upper(n)]`: for each name `n`, make it uppercase. Square brackets `[ ]` give a **list**: `["ASHA", "BRAM", "CHEN", "DINA"]`.
- `[for n in var.names : n if length(n) > 3]`: same, but **keep only** names where the `if` test is true. Result: `["asha", "bram", "chen", "dina"]` has all four names with length 4, so all stay. Try changing the test to `> 4` and you get an empty list.
- `{ for n in var.names : n => length(n) }`: curly braces `{ }` give a **map**. The part before `=>` is the key, the part after is the value: `{ asha = 4, bram = 4, ... }`.

Looping over a map gives you the key and the value:

```hcl
variable "ports" {
  default = { web = 80, api = 8080, db = 5432 }
}

locals {
  port_labels = [for svc, port in var.ports : "${svc}:${port}"]
}
```

Result: `["api:8080", "db:5432", "web:80"]`. Terraform orders map keys alphabetically.

# Splat expressions

```hcl
locals {
  servers = [
    { name = "a", ip = "10.0.0.1" },
    { name = "b", ip = "10.0.0.2" },
  ]
  server_ips = local.servers[*].ip
}
```

`local.servers[*].ip` means "from every item in the list, take the `ip` field". Result: `["10.0.0.1", "10.0.0.2"]`. It is a short version of `[for s in local.servers : s.ip]`.

You will use splats a lot later: `google_compute_instance.web[*].name`.

# Putting it to work

```hcl
resource "terraform_data" "demo" {
  input = {
    greeting = local.greeting
    size     = local.machine_size
    replicas = local.replica_count
  }
}
```

`terraform_data` stores whatever you give in `input`. Read it back through `terraform_data.demo.output`. It lets you see a result inside state, without any cloud.

---

## 🧪 Hands-on

1. Go into the folder:

   ```bash
   cd terraform-tutorial/08-expressions-conditionals-and-for
   ```

2. Initialise:

   ```bash
   terraform init
   ```

   ✅ You should see `Terraform has been successfully initialized!`

3. Apply with defaults (`dev`):

   ```bash
   terraform apply
   ```

   Type `yes`.

   ✅ You should see `Apply complete! Resources: 1 added` and outputs such as:

   ```text
   greeting      = "Hello, DEV!"
   machine_size  = "small"
   replica_count = 1
   total_cpu     = 7
   server_ips    = ["10.0.0.1", "10.0.0.2"]
   ```

4. Flip the conditional to `prod`:

   ```bash
   terraform apply -var="environment=prod"
   ```

   ✅ You should see `machine_size = "large"`, `replica_count = 5` and `greeting = "Hello, PROD!"`.

5. Change the list from the command line:

   ```bash
   terraform apply -var='names=["ann","robert","li"]'
   ```

   ✅ You should see `upper_names = ["ANN", "ROBERT", "LI"]` and `long_names = ["robert"]`. Only `robert` is longer than 3 letters.

6. Try the interactive console to experiment freely:

   ```bash
   terraform console
   ```

   Type `[for n in var.names : upper(n)]` and press Enter. Press `Ctrl+D` to leave.

   ✅ You should see the list of uppercase names printed back.

**What just happened?** Terraform calculated every local using your inputs and printed them as outputs. Changing one variable (`environment`) changed several results at once, because they all depend on it. That is the power of expressions: one piece of code, many outcomes. `terraform console` is a great playground. It evaluates any expression without changing anything.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`. ✅ You should see `Destroy complete! Resources: 1 destroyed.` There are no files to remove.

## ⚠️ Common mistakes

- **Using `=` instead of `==` in a condition.** One `=` assigns. Two compare.
- **Mixing types in a conditional** like `cond ? "a" : 5`. Both sides must match.
- **Wrong brackets in a `for`.** `[ ]` makes a list and `{ }` makes a map. A map needs the `=>` arrow.
- **Duplicate keys when building a map.** `{ for n in names : length(n) => n }` fails if two names have the same length. Use `...` after the value to group, or pick a unique key.
- **Writing very long one-line expressions.** Break them into small locals with clear names.
- **Forgetting that `terraform_data` is not a real thing.** It only stores values. It does not create a server.

## ✅ Check yourself

1. How do you read `a ? b : c` in plain words?
2. What is the difference between `[for ...]` and `{for ...}`?
3. How do you keep only some items in a `for` expression?
4. What does `list[*].ip` do?
5. Which command lets you test expressions without changing anything?

<details>
<summary>Answers</summary>

1. If `a` is true use `b`, otherwise use `c`.
2. Square brackets build a list. Curly braces build a map, and need `key => value`.
3. Add an `if` test at the end: `[for x in list : x if test]`.
4. It collects the `ip` field from every item in the list and returns them as a new list.
5. `terraform console`.

</details>

## 📚 Official docs

- [Expressions overview](https://developer.hashicorp.com/terraform/language/expressions)
- [Conditional expressions](https://developer.hashicorp.com/terraform/language/expressions/conditionals)
- [`for` expressions](https://developer.hashicorp.com/terraform/language/expressions/for)
- [Splat expressions](https://developer.hashicorp.com/terraform/language/expressions/splat)
- [`terraform_data` resource](https://developer.hashicorp.com/terraform/language/resources/terraform-data)
- [`terraform console`](https://developer.hashicorp.com/terraform/cli/commands/console)

**Next:** [09 – count, for_each and dynamic blocks](../09-count-for-each-and-dynamic-blocks/Readme.md)
