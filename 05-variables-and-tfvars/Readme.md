# Variables and tfvars Files  🏗️

Hardcoded values make code useless for a second environment. **Variables** turn your config into a reusable template. In this module you learn variable types, defaults, validation, and the many ways to pass values in.

## 🧠 The big idea (real-world analogy)

Think of **an order form at a sandwich shop**.

- The form has blanks: bread, filling, size. The kitchen (your code) stays the same.
- Each customer fills the blanks differently and gets a different sandwich.
- Some blanks have a default ("white bread"). Some are required.
- The shop can refuse silly orders ("size 500").

| Sandwich shop | Terraform |
|---|---|
| Order form blank | `variable` block |
| Default choice | `default = ...` |
| Filled-in form | `.tfvars` file or `-var` flag |
| "We refuse that order" | `validation` block |
| Secret handed over privately | `TF_VAR_...` environment variable |

> ⚠️ **Where the analogy breaks:** a sandwich form is thrown away after the order. Variable values can end up **inside the state file**, so treat sensitive ones carefully (module 18).

## 🤔 Why do we need this?

Without variables you copy the whole folder for `dev`, `staging` and `prod`, then edit each copy. Copies drift apart and bugs hide in the differences. With variables you keep **one** code and many small value files.

## ⚡ In one minute

- Declare an input with `variable "name" { ... }`. Read it with `var.name`.
- Common arguments: `type`, `default`, `description`, `validation`, `sensitive`.
- Types: `string`, `number`, `bool`, `list(...)`, `map(...)`, `object({...})`.
- No default means Terraform **requires** a value.
- Set values with: `-var`, `-var-file`, `terraform.tfvars`, `*.auto.tfvars`, or `TF_VAR_name`.
- If the same variable is set many ways, the **later/stronger** source wins (order below).

## 🧱 What you will build

One config that writes config files. You will change its output only by changing values, never code.

```
  variables.tf  ┐
  main.tf       ├─► same code ─► dev values ─► out/shop-dev-0.txt
  your values  ─┘               prod values ─► out/shop-prod-0..2.txt
```

**Time: 35 min | Cost: free**

## 📖 Words you'll see

- **Input variable:** a value you pass **into** a config.
- **Default:** the value used when you give none.
- **Type constraint:** the kind of value allowed.
- **Validation:** your own rule that rejects bad values.
- **tfvars file:** a plain file of `name = value` lines.
- **Sensitive:** marks a value so Terraform hides it in output.
- **`count`:** makes many copies of a resource (module 09 goes deeper).

## 🛠️ Before you start

- Terraform installed.
- **Cost: free.** Local files only.
- This folder has `variables.tf`, `main.tf` and a `.gitignore`. In the hands-on you will create the `.tfvars` files yourself.

## 🧩 Concept 1: Declare and use a variable

```hcl
variable "app_name" {
  description = "Name of the app. Used in file names."
  type        = string
  default     = "demo"
}
```

Use it as `var.app_name`:

```hcl
filename = "${path.module}/out/${var.app_name}-${var.env}-${count.index}.txt"
```

- `description` documents the variable. Always write one.
- `type = string` rejects values of the wrong kind.
- `default = "demo"` makes the variable optional.
- Without `default`, Terraform **asks** (or fails in automation) when no value is given.

## 🧩 Concept 2: Types

```hcl
variable "replicas" { type = number }
variable "debug"    { type = bool }
variable "tags"     { type = list(string) }
variable "settings" { type = map(string) }
```

Values in code or tfvars:

```hcl
replicas = 3
debug    = true
tags     = ["prod", "critical"]
settings = {
  color = "red"
  tier  = "gold"
}
```

- `list(string)` is ordered, like `["a", "b"]`.
- `map(string)` is key = value pairs.
- `object({ name = string, size = number })` is a fixed shape with different types per key. Use it to group related settings.

Example of an object:

```hcl
variable "server" {
  type = object({
    name = string
    size = number
  })
}
```

## 🧩 Concept 3: Validation

```hcl
variable "replicas" {
  type    = number
  default = 1

  validation {
    condition     = var.replicas >= 1 && var.replicas <= 5
    error_message = "replicas must be between 1 and 5."
  }
}
```

- `condition` must be `true` for the value to be accepted.
- `error_message` is what the person sees if it is `false`.
- Terraform checks this at **plan time**, before anything is created. Cheap early failure.

Another useful check:

```hcl
condition = contains(["dev", "staging", "prod"], var.env)
```

## 🧩 Concept 4: Ways to set values

```bash
# 1. Command line
terraform plan -var="app_name=blog"

# 2. A named file
terraform plan -var-file="prod.tfvars"

# 3. Environment variable (prefix TF_VAR_)
export TF_VAR_app_name=blog
terraform plan
```

Files that load **automatically**:

- `terraform.tfvars`
- `terraform.tfvars.json`
- any file ending in `.auto.tfvars`

A `.tfvars` file looks like this (no `variable` keyword, only values):

```hcl
app_name = "shop"
env      = "dev"
```

### Who wins? (low to high priority)

1. `default` in the variable block
2. `TF_VAR_...` environment variables
3. `terraform.tfvars` then `terraform.tfvars.json`
4. `*.auto.tfvars` (alphabetical)
5. `-var` and `-var-file` on the command line (last one wins)

> 💡 Rule of thumb: the closer to the command line, the stronger.

## 🧩 Concept 5: Secrets and tfvars

- tfvars files often hold environment-specific settings. Some may hold secrets.
- **Never commit secret values.** Keep secret files out of Git with `.gitignore`.
- For real secrets, prefer environment variables (`TF_VAR_...`) or a secret manager. Module 18 covers this properly.
- `sensitive = true` hides a variable from plan output, but the value is **still stored in state**.

```hcl
variable "db_password" {
  type      = string
  sensitive = true
}
```

## 🧩 Concept 6: Variables versus locals and outputs

- **Variable:** value coming **in** from outside.
- **Local:** a named calculation **inside** (module 06).
- **Output:** value going **out** (module 06).

## 🧪 Hands-on

**1. Enter the folder and initialize.**

```bash
cd terraform-tutorial/05-variables-and-tfvars
terraform init
```

✅ You should see `Terraform has been successfully initialized!`

**2. Run with defaults only.**

```bash
terraform apply
```

Type `yes`.

✅ You should see `1 added` and `files = ["./out/demo-dev-0.txt"]`. The default `env` is `dev`, the default `app_name` is `demo`.

```bash
cat out/demo-dev-0.txt
```

✅ You should see `app = demo`, `env = dev`, `debug = false`, `tags = learning` and `settings = {"color":"blue"}`.

**3. Override with `-var`.**

```bash
terraform apply -var="app_name=blog" -var="replicas=2"
```

Type `yes`.

✅ You should see new files `blog-dev-0.txt` and `blog-dev-1.txt` created, and `demo-dev-0.txt` destroyed (the filename changed).

**4. Create your own value files.** Make a file named `terraform.tfvars` that loads automatically:

```bash
cat > terraform.tfvars <<'EOF'
app_name = "shop"
env      = "dev"
EOF
```

Now make a second file for production, which you pass by hand:

```bash
cat > prod.tfvars <<'EOF'
app_name = "shop"
env      = "prod"
replicas = 3
debug    = false
tags     = ["prod", "critical"]
settings = {
  color = "red"
  tier  = "gold"
}
EOF
```

**5. Apply with the auto-loaded file.**

```bash
terraform apply
```

Type `yes`.

✅ You should see `out/shop-dev-0.txt`. Terraform used `terraform.tfvars` without being told.

**6. Apply with the prod file.**

```bash
terraform apply -var-file="prod.tfvars"
```

Type `yes`.

✅ You should see three files: `shop-prod-0.txt`, `shop-prod-1.txt`, `shop-prod-2.txt`.

**7. Test priority.** The command line should beat the file:

```bash
terraform plan -var-file="prod.tfvars" -var="replicas=1"
```

✅ You should see only one `shop-prod-*` file kept. `-var` came last and won.

**8. Test the environment variable route.**

```bash
export TF_VAR_app_name=envdemo
terraform plan
unset TF_VAR_app_name
```

✅ The environment variable is **weaker** than `terraform.tfvars`, so the plan still says `shop`. (Move `app_name` out of the file to see it win.)

**9. Break validation on purpose.**

```bash
terraform plan -var="env=banana"
terraform plan -var="replicas=9"
```

✅ You should see `Error: Invalid value for variable` with your `error_message`. Nothing is built.

**What just happened?** The code never changed. Only the values did. Terraform picked values from defaults, auto-loaded files, `-var-file` and `-var`, using the priority order. Validation stopped bad input at plan time.

> 📝 **`.gitignore` note:** this folder's `.gitignore` already ignores `.terraform/`, state files and `out/`. If a tfvars file ever holds secrets, add its name to `.gitignore` before your first commit.

## 🧹 Clean up

```bash
terraform destroy -var-file="prod.tfvars"
terraform destroy
rm -rf .terraform .terraform.lock.hcl terraform.tfstate terraform.tfstate.backup out
rm -f terraform.tfvars prod.tfvars
```

✅ You should see `Destroy complete!` Run `ls` to confirm only `main.tf`, `variables.tf`, `Readme.md` remain.

## ⚠️ Common mistakes

- **Wrong type for a value**, like `replicas = "3"` where a number is expected. Terraform often converts it, but not always. Use the right type.
- **Committing secret values** in `terraform.tfvars`. Use environment variables or a secret manager.
- **Writing the `variable` keyword inside a `.tfvars` file.** tfvars hold only `name = value`.
- **Forgetting that `.tfvars` auto-loading depends on the name.** `prod.tfvars` is *not* loaded unless you pass `-var-file`. Use `prod.auto.tfvars` for auto-load.
- **Unknown variable in tfvars.** Setting a name that is not declared gives a warning or error.
- **Thinking `sensitive = true` encrypts anything.** It only hides output. State still holds the value.
- **No `description`.** Teammates cannot tell what a variable is for.

## ✅ Check yourself

1. How do you read a variable named `region` in code?
2. What happens when a variable has no default and you pass nothing?
3. Name three ways to set a variable's value.
4. Which wins: `terraform.tfvars` or `-var` on the command line?
5. What is the `validation` block for, and when does it run?
6. Does `sensitive = true` keep a value out of the state file?

<details>
<summary>Answers</summary>

1. `var.region`.
2. Terraform asks you to type it. In automation it fails with an error.
3. `-var`, `-var-file`, `terraform.tfvars`, `*.auto.tfvars`, `TF_VAR_name` environment variable.
4. `-var`. Command-line values are strongest.
5. It rejects bad values with your own message. It runs at plan time, before anything is created.
6. No. It only hides the value in CLI output. State can still contain it.

</details>

## 📚 Official docs

- [Input variables](https://developer.hashicorp.com/terraform/language/values/variables)
- [Type constraints](https://developer.hashicorp.com/terraform/language/expressions/type-constraints)
- [Custom validation](https://developer.hashicorp.com/terraform/language/expressions/custom-conditions)
- [Variable definition files (tfvars)](https://developer.hashicorp.com/terraform/language/values/variables#variable-definitions-tfvars-files)
- [count meta-argument](https://developer.hashicorp.com/terraform/language/meta-arguments/count)

**Next:** [06 – Outputs and locals](../06-outputs-and-locals/Readme.md)

