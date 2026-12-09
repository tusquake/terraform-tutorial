# Outputs and Locals  🏗️

## 🧠 The big idea (real-world analogy)

Think of a **kitchen**. Before cooking you write a few **sticky notes** on the fridge: "Salt = 1 tsp", "Oven = 180°C". You use those notes again and again, so you never retype them. When the meal is ready, you put a **receipt card** on the table that tells guests what was cooked.

| Analogy | Terraform term |
|---|---|
| Sticky note on the fridge | **Local value** (`locals`) |
| Ingredients someone hands you | **Input variable** (`variable`) |
| The receipt card on the table | **Output value** (`output`) |
| A card marked "secret recipe, do not show" | **`sensitive = true`** output |

> 💡 **Where the analogy breaks:** a sticky note can be changed by anyone. A local value is fixed by the code. You cannot pass a different value in from the command line. If you want that, use a variable.

## 🤔 Why do we need this?

Without locals and outputs:

- You copy the same text, like `"shop-dev-"`, in ten places. One typo and names stop matching.
- Complex expressions get repeated everywhere, so the code is hard to read.
- After `terraform apply`, you have to dig through the state file to find an IP address or a name you need.
- Other tools and other Terraform folders have no clean way to ask "what did you create?"

**Locals** remove the copy-paste. **Outputs** give you a clean list of results.

## ⚡ In one minute

- A **local value** is a named value you compute once and reuse. Declare it in `locals { }`, read it as `local.name`.
- A **variable** comes from *outside*. A **local** is calculated *inside*. They are different tools.
- An **output** prints a value after `apply` and stores it in state so you can read it later.
- Mark an output `sensitive = true` to hide it in normal screen output.
- Read outputs any time with `terraform output` (or `terraform output -raw NAME` for scripts).

## 🧱 What you will build

```text
variables (app_name, environment)
        |
        v
   locals  --->  full_name, common_labels
        |
        +--> local_file "info.txt"
        +--> random_pet / random_password
        |
        v
    outputs  (full_name, labels, info_file_path, db_password)
```

Everything is local and free. No cloud account is needed.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **local value** | A named value calculated inside your code |
| **output** | A value Terraform shows and saves after apply |
| **sensitive** | A flag that hides a value from screen output |
| **interpolation** | Putting a value inside a string with `${...}` |
| **`path.module`** | The folder that holds the current `.tf` file |

## 🛠️ Before you start

- Terraform installed. Check with `terraform version`.
- You have done modules 01 to 05 (you know `init`, `plan`, `apply`, `variable`).
- Cost: **free**. This module only uses the `random` and `local` providers. Nothing leaves your laptop.

---

# Locals

## Declare and use a local

```hcl
variable "app_name" {
  type    = string
  default = "shop"
}

variable "environment" {
  type    = string
  default = "dev"
}

locals {
  name_prefix = "${var.app_name}-${var.environment}"
  full_name   = "${local.name_prefix}-${random_pet.suffix.id}"

  common_labels = {
    app         = var.app_name
    environment = var.environment
    managed_by  = "terraform"
  }
}
```

What each part does:

- `locals { ... }` is a block that holds one or more named values. You can have many `locals` blocks.
- `name_prefix` joins two variables with a dash. With the defaults it becomes `shop-dev`.
- `full_name` uses *another local* (`local.name_prefix`) and a resource attribute (`random_pet.suffix.id`). Locals can build on each other. Terraform works out the right order.
- `common_labels` is a **map** (a set of key = value pairs). Handy when many resources need the same tags.

Read a local with `local.NAME` (singular `local`, even though the block is `locals`).

```hcl
content = "name: ${local.full_name}"
```

> 💡 **Plain English:** `${ ... }` inside quotes means "calculate what is inside and paste the result here".

## Variable or local? A quick rule

| Question | Use |
|---|---|
| Should the user be able to change it when running Terraform? | **variable** |
| Is it a calculation or a name built from other things? | **local** |
| Do I repeat the same expression three times? | **local** |

Do not overuse locals. If a value is used once and is already clear, just write it in place.

---

# Outputs

## Declare an output

```hcl
output "full_name" {
  description = "The generated name for our app."
  value       = local.full_name
}

output "db_password" {
  description = "A generated password. Hidden in normal output."
  value       = random_password.db.result
  sensitive   = true
}
```

What each part does:

- `output "full_name"` names the output. This name is what you type in `terraform output full_name`.
- `description` is a note for humans. It is optional but a very good habit.
- `value` is the thing to show. It can be a string, number, list, map, a whole resource, anything.
- `sensitive = true` makes Terraform print `<sensitive>` instead of the real value in the plan, apply and `terraform output` list.

## Sensitive does NOT mean encrypted

This is the most important thing to learn here.

- `sensitive = true` only hides the value **on screen**.
- The real value is still saved as **plain text** in the state file (`terraform.tfstate`).
- Anyone who can read the state file can read the secret.

That is why `.gitignore` must contain `*.tfstate` and `*.tfstate.*`. Never commit state to git. This folder already has a `.gitignore` that does it. (Module 18 goes deeper on secrets.)

## Reading outputs later

```bash
terraform output                    # list all (sensitive ones are hidden)
terraform output full_name          # one value, with quotes
terraform output -raw full_name     # one value, no quotes, good for scripts
terraform output -json              # everything as JSON (sensitive values ARE shown here)
terraform output -raw db_password   # shows a sensitive value on request
```

---

## 🧪 Hands-on

1. Go into the folder:

   ```bash
   cd terraform-tutorial/06-outputs-and-locals
   ```

2. Download the providers:

   ```bash
   terraform init
   ```

   ✅ You should see: `Terraform has been successfully initialized!`

3. Preview the plan:

   ```bash
   terraform plan
   ```

   ✅ You should see: `Plan: 3 to add, 0 to change, 0 to destroy.` and the output names listed under `Changes to Outputs`. The `db_password` shows `(sensitive value)`.

4. Apply:

   ```bash
   terraform apply
   ```

   Type `yes` when asked.

   ✅ You should see: `Apply complete! Resources: 3 added` followed by an `Outputs:` section like:

   ```text
   db_password    = <sensitive>
   full_name      = "shop-dev-gentle-otter"
   info_file_path = "./info.txt"
   labels = {
     "app"         = "shop"
     "environment" = "dev"
     "managed_by"  = "terraform"
   }
   ```

   (Your pet name will be different. It is random.)

5. Read outputs on their own:

   ```bash
   terraform output full_name
   terraform output -raw db_password
   cat info.txt
   ```

   ✅ You should see the name, then a 16-character password, then the contents of `info.txt`.

6. Change a variable and see locals update:

   ```bash
   terraform apply -var="environment=test"
   ```

   ✅ You should see `info.txt` updated in place and the output `full_name` now starts with `shop-test-`.

**What just happened?** Terraform read your variables, calculated the locals, made a random pet name and a random password, and wrote a file whose text came from those locals. Outputs were then saved in the state file. When you changed `environment`, only the things that used it were updated. The random pet stayed the same because nothing about it changed.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`. ✅ You should see `Destroy complete! Resources: 3 destroyed.` The `info.txt` file is removed too.

## ⚠️ Common mistakes

- **Writing `locals.name` instead of `local.name`.** Declare with `locals`, read with `local`.
- **Thinking `sensitive = true` encrypts the value.** It only hides it on screen. State still holds it in plain text.
- **Forgetting `sensitive = true` on an output built from a sensitive value.** Terraform will stop with an error and ask you to add it.
- **Making locals refer to each other in a circle** (a uses b, b uses a). Terraform reports a cycle error.
- **Overusing locals** for values used once. It makes code harder, not easier, to read.
- **Committing `terraform.tfstate` to git.** Keep it in `.gitignore`.

## ✅ Check yourself

1. What is the difference between a variable and a local value?
2. How do you read a local named `full_name`?
3. What does `sensitive = true` do, and what does it NOT do?
4. Which command prints one output with no quotes, ready for a script?
5. Can one local use another local?

<details>
<summary>Answers</summary>

1. A variable is an input that comes from outside (command line, tfvars file, default). A local is a value calculated inside the code and cannot be set from outside.
2. `local.full_name`.
3. It hides the value in plan, apply and the `terraform output` list. It does not encrypt it. The value is still in state as plain text.
4. `terraform output -raw NAME`.
5. Yes. Terraform works out the order. Just avoid circles.

</details>

## 📚 Official docs

- [Local values](https://developer.hashicorp.com/terraform/language/values/locals)
- [Output values](https://developer.hashicorp.com/terraform/language/values/outputs)
- [The `terraform output` command](https://developer.hashicorp.com/terraform/cli/commands/output)
- [random provider](https://registry.terraform.io/providers/hashicorp/random/latest/docs)
- [local provider](https://registry.terraform.io/providers/hashicorp/local/latest/docs)

**Next:** [07 – Data sources](../07-data-sources/Readme.md)
