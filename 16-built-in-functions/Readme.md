# Terraform Built-in Functions  🏗️

## 🧠 The big idea (real-world analogy)

Think of a **kitchen drawer of tools**. A peeler peels. A scale weighs. A grater grates. You do not build a peeler every time. You grab it and use it on your ingredient.

| Analogy | Terraform term |
|---|---|
| The drawer of tools | **Built-in functions** |
| A tool (peeler) | **A function**, like `upper()` |
| The ingredient | **The argument** you pass in |
| The prepared food | **The return value** |
| Trying a tool on the counter first | **`terraform console`** |

> 💡 **Where the analogy breaks:** in a real kitchen you can buy any gadget. Terraform has a **fixed list** of functions. You cannot write your own. You combine the built-in ones.

## 🤔 Why do we need this?

Real configs need small bits of data work:

- Make a name lower case and replace spaces with dashes.
- Split a network range into smaller ranges for subnets.
- Merge default tags with extra tags.
- Read a JSON string.
- Pick a fallback when a value is empty.

Without functions you would hard-code every value. Functions let the config **compute** values.

## ⚡ In one minute

- A function call looks like `name(arg1, arg2)`, for example `upper("hi")`.
- Functions return a value. They never change anything by themselves.
- You **cannot** define your own functions. Terraform has a fixed set.
- **`terraform console`** is a safe playground. Try any function there.
- Functions fall in groups: string, number, collection (lists and maps), encoding, file, network, date/time.
- Use `...` after a list to spread it into separate arguments, like `max(local.nums...)`.

## 🧱 What you will build

A config with only **outputs** that show function results, plus one small JSON file.

```text
locals (name, tags, prices, nums, json)
        │
        ▼  functions
outputs: string_functions, number_functions,
         collection_functions, encoding_functions,
         network_functions, fallback_functions
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| Function | A built-in tool that takes values and returns a value |
| Argument | A value you give a function |
| List | An ordered group: `["a", "b"]` |
| Map | Key and value pairs: `{ a = 1 }` |
| CIDR | A way to write a network range, like `10.0.0.0/16` |
| Expansion (`...`) | Turn a list into separate arguments |

## 🛠️ Before you start

- Finish modules 06 and 08.
- Uses only the `local` provider. **It is free**, no cloud account.
- Work inside `16-built-in-functions`.

---

# Try functions in the console first

```bash
terraform console
```

Then type things and press Enter:

```text
> upper("hello")
"HELLO"
> length(["a", "b", "c"])
3
> exit
```

The console is read-only. Nothing is created. Use it any time you are unsure what a function returns.

---

# String functions

```hcl
trimspace("  My Cool App  ")                        # "My Cool App"
upper("abc")                                        # "ABC"
lower("ABC")                                        # "abc"
replace("my cool app", " ", "-")                    # "my-cool-app"
join(",", ["web", "api", "db"])                     # "web,api,db"
split(",", "a,b,c")                                 # ["a", "b", "c"]
format("%s has %d tags", "app", 3)                  # "app has 3 tags"
```

- `trimspace` removes spaces at both ends.
- `replace(text, find, new)` swaps text.
- `join` glues list items into one string. `split` does the reverse.
- `format` fills in placeholders: `%s` for text, `%d` for whole numbers.

---

# Number functions

```hcl
max(5, 2, 9, 1)        # 9
min(5, 2, 9, 1)        # 1
ceil(4.2)              # 5 (round up)
floor(4.8)             # 4 (round down)
```

When your numbers are in a list, spread them with `...`:

```hcl
max(local.nums...)     # same as max(5, 2, 9, 1)
```

`max(local.nums)` without `...` would fail, because `max` wants separate numbers, not one list.

---

# Collection functions (lists and maps)

```hcl
length(["web", "api", "db"])                  # 3
contains(["web", "api", "db"], "api")         # true
element(["web", "api", "db"], 0)              # "web"
slice(["web", "api", "db"], 0, 2)             # ["web", "api"]
sort(["pear", "apple", "plum"])               # ["apple", "pear", "plum"]
distinct(["a", "a", "b"])                     # ["a", "b"]
flatten([["a"], ["b", "c"]])                  # ["a", "b", "c"]
keys({ apple = 3, pear = 5 })                 # ["apple", "pear"]
values({ apple = 3, pear = 5 })               # [3, 5]
merge({ a = 1 }, { b = 2 })                   # { a = 1, b = 2 }
lookup({ apple = 3 }, "kiwi", 0)              # 0 (fallback)
```

- `slice(list, start, end)`: `end` is **not** included.
- `merge` joins maps. If both have the same key, the **later** map wins. This is perfect for "default tags plus extra tags".
- `lookup(map, key, default)` is the safe way to read a key that may be missing.

---

# Encoding functions

```hcl
jsondecode("{\"port\": 8080}").port           # 8080
jsonencode({ name = "app", ports = [80, 443] })
base64encode("hello")                         # "aGVsbG8="
md5("hello")                                  # "5d41402a..."
```

- `jsonencode` turns Terraform data into a JSON string. `jsondecode` does the opposite.
- Handy for writing config files and policies.

---

# Network functions

```hcl
cidrsubnet("10.0.0.0/16", 8, 1)    # "10.0.1.0/24"
cidrsubnet("10.0.0.0/16", 8, 2)    # "10.0.2.0/24"
cidrhost("10.0.1.0/24", 5)         # "10.0.1.5"
```

- `cidrsubnet(range, extra_bits, number)` slices a big range into smaller ones. `/16` plus 8 extra bits gives `/24`. The last number picks which slice.
- `cidrhost(range, n)` gives the n-th address in a range.
- You will use these in the GCP networking module (20).

---

# Fallback functions

```hcl
coalesce("", "fallback")                  # "fallback" (first non-empty value)
try(local.prices["kiwi"], "none")         # "none"
```

- `coalesce` returns the first argument that is not null or empty.
- `try` runs an expression and, if it fails, uses the fallback instead of crashing.

---

# Files

```hcl
file("${path.module}/demo.json")          # read a file as text
filemd5("${path.module}/demo.json")       # a fingerprint of the file
templatefile("${path.module}/t.tftpl", { name = "app" })   # fill a template
```

- `path.module` is the folder of the current module. Always use it for paths, so the code works from any folder.
- `file()` only works on files that exist **before** plan starts.

---

# Time (a short note)

- `timestamp()` returns the current time. It changes every run, so it can cause a change on every plan. Use it carefully.
- `formatdate("YYYY-MM-DD", timestamp())` makes it readable.

---

## 🧪 Hands-on

**1. Initialise.**

```bash
cd terraform-tutorial/16-built-in-functions
terraform init
```

✅ You should see `Terraform has been successfully initialized!`

**2. Open the console and try a few.**

```bash
terraform console
```

```text
> upper("terraform")
> replace("my cool app", " ", "-")
> cidrsubnet("10.0.0.0/16", 8, 3)
> merge({ env = "dev" }, { team = "web" })
> exit
```

✅ You should see `"TERRAFORM"`, `"my-cool-app"`, `"10.0.3.0/24"` and `{ "env" = "dev", "team" = "web" }`.

**3. Check the outputs without creating anything.**

```bash
terraform plan
```

✅ You should see the output blocks listed, for example `string_functions`, with `trimmed = "My Cool App"` and `slug = "my-cool-app"`, and `network_functions` with `subnet_1 = "10.0.1.0/24"`.

**4. Apply to create the JSON file.**

```bash
terraform apply
```

Type `yes`.

✅ You should see `Apply complete! Resources: 1 added.` and all outputs printed.

**5. Read the file back with the console.**

```bash
cat demo.json
terraform console
```

```text
> jsondecode(file("demo.json")).tags
> length(jsondecode(file("demo.json")).tags)
> exit
```

✅ You should see `["web","api","db"]` in the file, then a list of three items and then `3` in the console.

> **What just happened?** `jsonencode` turned a Terraform object into JSON text that `local_file` wrote to disk. In the console, `file()` read it and `jsondecode` turned it back into data. Functions are the glue between your values.

**6. Experiment.** In `main.tf`, add a new local `my_list = ["c", "a", "b", "a"]` and an output `value = distinct(sort(local.my_list))`. Run `terraform plan`.

✅ You should see `["a", "b", "c"]`.

## 🧹 Clean up

```bash
terraform destroy
rm -f demo.json terraform.tfstate terraform.tfstate.backup
```

✅ You should see `Destroy complete! Resources: 1 destroyed.`

## ⚠️ Common mistakes

- **Passing a list to `max()` or `min()` without `...`.** They need separate arguments.
- **Using single quotes.** Terraform strings use double quotes only.
- **Forgetting `path.module` in file paths.** The path then depends on where you run Terraform.
- **Using `timestamp()` in a resource.** It changes every run and causes endless diffs.
- **Using `file()` on a file that another resource creates.** `file()` needs the file at plan time. Use a data source or the resource's own content instead.
- **Assuming you can write your own function.** You cannot. Combine the built-in ones, or use `locals`.

## ✅ Check yourself

1. Which command lets you try a function without changing anything?
2. What does `merge({a=1}, {a=2})` return, and why?
3. What does `...` do in `max(local.nums...)`?
4. What does `cidrsubnet("10.0.0.0/16", 8, 1)` return?
5. When would you use `try()` or `lookup()` with a fallback?
6. Why is `timestamp()` risky inside a resource?

<details>
<summary>Answers</summary>

1. `terraform console`.
2. `{ a = 2 }`. When keys clash, the later map wins.
3. It expands the list into separate arguments, as if you typed `max(5, 2, 9, 1)`.
4. `"10.0.1.0/24"`.
5. When a key or attribute might be missing and you want a default instead of an error.
6. It returns a new value on every run, so Terraform sees a change every time.

</details>

## 📚 Official docs

- [Functions overview](https://developer.hashicorp.com/terraform/language/functions)
- [String functions](https://developer.hashicorp.com/terraform/language/functions#string-functions)
- [cidrsubnet](https://developer.hashicorp.com/terraform/language/functions/cidrsubnet)
- [merge](https://developer.hashicorp.com/terraform/language/functions/merge)
- [terraform console](https://developer.hashicorp.com/terraform/cli/commands/console)
- [local_file resource](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/file)

**Next:** [17 – Provisioners and terraform_data](../17-provisioners-and-terraform-data/Readme.md)
