# Terraform Modules  🏗️

## 🧠 The big idea (real-world analogy)

Think of a **recipe card**. You write "how to make pancakes" once. Each time you cook, you only choose the inputs: how many people, with or without blueberries. The steps stay the same. You do not rewrite the recipe for every breakfast.

| Analogy | Terraform term |
|---|---|
| The recipe card | **Module** (a folder of `.tf` files) |
| The blank spots on the card ("how many people?") | **Input variables** |
| The finished pancakes | **Resources created** |
| "Serves 4, takes 20 minutes" printed on the card | **Outputs** |
| You, the cook, using the card | **Root module** calling the child module |

> 💡 **Where the analogy breaks:** a recipe card is just text. A module call really creates things, and each call keeps its own separate entries in state.

## 🤔 Why do we need this?

Without modules:

- You copy and paste the same 40 lines for every bucket, server or network. Fix a bug once, and you must remember to fix it in ten places.
- Everyone builds the "same" thing a little differently.
- One giant folder with hundreds of resources is hard to read.

A module gives you **one tested recipe**, used many times with different inputs.

## ⚡ In one minute

- A **module** is simply a folder that contains `.tf` files.
- The folder you run `terraform apply` in is the **root module**. Every other module is a **child module**.
- You use a child module with a `module "name" { source = "..." }` block.
- **Inputs** go in as variables. **Results** come out as outputs.
- You can call the same module many times with different inputs.
- Modules can come from a local folder, a Git repo or the public Terraform Registry.

## 🧱 What you will build

One small child module that writes a greeting file. The root calls it twice.

```text
13-modules/
├── main.tf                      <- root: calls the module twice
└── modules/
    └── greeting_file/           <- the child module (the recipe)
        ├── main.tf              <- the resource
        ├── variables.tf         <- inputs
        └── outputs.tf           <- outputs

Result:
  module.welcome  ──►  out/welcome.txt  "Welcome, learner!"
  module.goodbye  ──►  out/goodbye.txt  "GOODBYE, LEARNER!"
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| Root module | The folder you run Terraform in |
| Child module | A module that another module calls |
| `source` | Where the module code lives |
| Input variable | A value you pass **into** a module |
| Output | A value a module hands **back** |
| `path.module` / `path.root` | The folder of the current module / of the root module |

## 🛠️ Before you start

- Finish modules 05 and 06 (variables and outputs).
- This module uses only the `local` provider. **It is free**, no cloud account.
- Work inside `13-modules`.

---

# What is inside a module?

The child module here has three files. The names are a convention, Terraform reads all `.tf` files in the folder.

**`variables.tf`: the inputs**

```hcl
variable "file_name" {
  description = "File name without the .txt ending."
  type        = string
}

variable "shout" {
  type    = bool
  default = false
}
```

- A variable with **no `default`** is required. The caller must provide it.
- A variable **with a `default`** is optional.

**`main.tf`: the work**

```hcl
locals {
  raw_text = "${var.greeting}, ${var.who}!"
  text     = var.shout ? upper(local.raw_text) : local.raw_text
}

resource "local_file" "this" {
  filename = "${path.root}/out/${var.file_name}.txt"
  content  = "${local.text}\n"
}
```

- `locals` builds the message. If `shout` is true, it is made upper case.
- `path.root` is the folder where you ran Terraform. So both files end up in `13-modules/out/`.
- The resource is named `this`. That is a common habit when a module makes one main thing.

**`outputs.tf`: the results**

```hcl
output "file_path" {
  value = local_file.this.filename
}

output "text" {
  value = local.text
}
```

> 💡 Outside code cannot peek inside a module. The **only** way to get something out is an output.

---

# Calling a module

```hcl
module "welcome" {
  source = "./modules/greeting_file"

  file_name = "welcome"
  greeting  = "Welcome"
  who       = "learner"
}
```

- `module "welcome"` gives this use of the module a name.
- `source` points to the folder. `./` means "relative to here".
- Every other line is an **input variable** from the module.

To read a module's output: `module.welcome.file_path`.

## Calling it twice

```hcl
module "goodbye" {
  source = "./modules/greeting_file"

  file_name = "goodbye"
  greeting  = "Goodbye"
  who       = "learner"
  shout     = true
}
```

Same recipe, different inputs. Terraform tracks them separately. Their state addresses are:

```text
module.welcome.local_file.this
module.goodbye.local_file.this
```

---

# Where can `source` point?

| Source | Example |
|---|---|
| Local folder | `source = "./modules/greeting_file"` |
| Terraform Registry | `source = "terraform-google-modules/network/google"` with `version = "~> 9.0"` |
| Git repository | `source = "git::https://github.com/org/repo.git//modules/x?ref=v1.2.0"` |

- For registry and Git modules, **pin a version** so a surprise update cannot break you.
- After you add or change a module `source`, run `terraform init` again. It copies or downloads the module.

---

# Good module habits

- **One job per module.** "A network" is good. "Everything for my company" is too much.
- **Few, clear inputs** with descriptions and types.
- **Useful outputs** for things callers need (IDs, names, addresses).
- **No hidden surprises**: do not hard-code project IDs or regions. Take them as variables.
- **Declare required providers** inside the module, but let the root module configure the `provider` block.

---

## 🧪 Hands-on

**1. Go to the folder and initialise.**

```bash
cd terraform-tutorial/13-modules
terraform init
```

✅ You should see `Initializing modules...` with lines for `welcome` and `goodbye`, then `Terraform has been successfully initialized!`

**2. See the plan.**

```bash
terraform plan
```

✅ You should see `Plan: 2 to add` with `module.welcome.local_file.this` and `module.goodbye.local_file.this`.

**3. Apply.**

```bash
terraform apply
```

Type `yes`.

✅ You should see `Apply complete! Resources: 2 added.` and the outputs `welcome_path` and `goodbye_text`.

**4. Read the files.**

```bash
cat out/welcome.txt
cat out/goodbye.txt
```

✅ You should see `Welcome, learner!` and `GOODBYE, LEARNER!`.

> **What just happened?** The same module ran twice. Only the inputs differed. The `shout` input turned on the upper-case path for `goodbye`.

**5. Look at the state addresses.**

```bash
terraform state list
```

✅ You should see `module.goodbye.local_file.this` and `module.welcome.local_file.this`.

**6. Change one input and re-plan.** In the root `main.tf`, change `who = "learner"` in the `welcome` module to `who = "friend"`.

```bash
terraform plan
```

✅ You should see only `module.welcome.local_file.this` marked for replacement. `goodbye` is untouched.

**7. Add a third use.** Copy the `welcome` block, call it `thanks` with `file_name = "thanks"` and `greeting = "Thanks"`. Run:

```bash
terraform init
terraform apply
```

✅ You should see `1 added` and a new file `out/thanks.txt`. A new module block needs `init` first.

## 🧹 Clean up

```bash
terraform destroy
rm -rf out terraform.tfstate terraform.tfstate.backup
```

✅ You should see `Destroy complete!`

## ⚠️ Common mistakes

- **Forgetting `terraform init` after adding a module.** You get "Module not installed".
- **Trying to read a resource inside a module directly** (`module.x.local_file.this`). Export it with an `output` instead.
- **Hard-coding project IDs or regions inside the module.** Make them variables.
- **Not pinning versions of registry or Git modules.** An update can change your infrastructure.
- **Huge "do everything" modules.** Keep them small and focused.
- **Putting `provider` blocks inside child modules.** Configure providers in the root.

## ✅ Check yourself

1. What is a module, in the simplest terms?
2. What is the difference between the root module and a child module?
3. How do you pass a value into a module? How do you get one out?
4. What state address does a resource inside `module "welcome"` get?
5. Why pin a version for a registry module?
6. You added a new `module` block. What command must you run before `plan`?

<details>
<summary>Answers</summary>

1. A folder of Terraform files that you can reuse.
2. The root is the folder you run Terraform in. A child is a module that the root (or another module) calls.
3. In with input variables set inside the `module` block. Out with `output` blocks, read as `module.NAME.OUTPUT`.
4. `module.welcome.local_file.this` (the module name, then the resource).
5. A newer version might change behaviour and surprise you.
6. `terraform init`.

</details>

## 📚 Official docs

- [Modules overview](https://developer.hashicorp.com/terraform/language/modules)
- [The module block](https://developer.hashicorp.com/terraform/language/block/module)
- [Module sources](https://developer.hashicorp.com/terraform/language/modules/sources)
- [Creating modules](https://developer.hashicorp.com/terraform/language/modules/develop)
- [Terraform Registry modules](https://registry.terraform.io/browse/modules)

**Next:** [14 – Remote state on GCS and locking](../14-remote-state-gcs-and-locking/Readme.md)
