# Install Terraform and Write Your First Config  🏗️

You will install Terraform, learn the shape of a `.tf` file, and build a small config with two resources where one depends on the other. Everything is local and free.

## 🧠 The big idea (real-world analogy)

Think of **writing a shopping list for a personal shopper**.

- You write the list (your `.tf` files).
- The shopper (Terraform) reads it, checks the pantry (state), and buys only what is missing.
- If one item depends on another ("pasta sauce for the pasta"), the shopper figures out the order.

| Shopping | Terraform |
|---|---|
| The list | `main.tf` |
| An item on the list | A `resource` block |
| Shop that sells it | A provider |
| Pantry check | State + `plan` |
| "Tell me what you bought" | `output` |

> ⚠️ **Where the analogy breaks:** a shopper does not remove things you take off the list. Terraform **does**: delete a resource from your code and the next apply destroys the real thing.

## 🤔 Why do we need this?

Before you can use Terraform you need it installed and you need to know what a config file looks like. Without this base, every later module (GCP, GKE, state) feels confusing. Here you learn the **vocabulary of a file** once.

## ⚡ In one minute

- Install with Homebrew: `brew tap hashicorp/tap` then `brew install hashicorp/tap/terraform`.
- Terraform reads **every `.tf` file** in the current folder as one config.
- The three block types you meet first: `terraform`, `resource`, `output`.
- A resource refers to another with `type.name.attribute`, for example `random_pet.name.id`.
- Terraform uses those references to decide the build order.
- `terraform fmt` tidies code. `terraform validate` checks it is valid.

## 🧱 What you will build

```
  random_pet.name  ──►  local_file.greeting
  (a random name)       (a file using that name)
                        │
                        ▼
                  outputs: pet_name, file_path
```

**Time: 25 min | Cost: free**

## 📖 Words you'll see

- **Block:** a chunk like `resource "x" "y" { ... }`.
- **Argument:** a `name = value` line inside a block.
- **Attribute:** a value a resource *gives back* after it is made (like `id`).
- **Reference:** using another resource's attribute in your code.
- **Output:** a value Terraform prints at the end.
- **Lock file:** `.terraform.lock.hcl`, remembers the exact provider versions.

## 🛠️ Before you start

- macOS with Homebrew. Check: `brew --version`.
- **Cost: free.** Only local files are made.

## 🧩 Concept 1: Install Terraform

```bash
brew tap hashicorp/tap
brew install hashicorp/tap/terraform
terraform version
```

What each line does:

- `brew tap hashicorp/tap` tells Homebrew where HashiCorp publishes Terraform.
- `brew install hashicorp/tap/terraform` installs it.
- `terraform version` prints the version, proving it works.

✅ You should see something like `Terraform v1.x.x on darwin_arm64`.

Optional but handy: turn on tab completion.

```bash
terraform -install-autocomplete
```

Open a new terminal tab afterward. This edits your shell profile, so skip it if unsure.

## 🧩 Concept 2: The `terraform` block

```hcl
terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
```

- `required_version` says "do not run me on a Terraform older than 1.5".
- `required_providers` lists the plug-ins you need.
- `source = "hashicorp/local"` is where to download it from (the public Registry).
- `version = "~> 2.5"` means "2.5 or newer, but below 3.0". This is the **pessimistic** operator. It protects you from surprise breaking changes.

## 🧩 Concept 3: A `resource` block

```hcl
resource "random_pet" "name" {
  length = 2
}
```

- `resource` starts the block.
- `"random_pet"` is the **type**. The part before `_` (`random`) tells Terraform which provider owns it.
- `"name"` is your **local name**. Pick anything. It must be unique among resources of the same type.
- `length = 2` is an argument: make a name with two words.

The full address of this resource is `random_pet.name`.

## 🧩 Concept 4: References and order

```hcl
resource "local_file" "greeting" {
  filename = "${path.module}/greeting-${random_pet.name.id}.txt"
  content  = "Hello from Terraform, I am ${random_pet.name.id}!\n"
}
```

- `${ ... }` pastes a value into a string. This is called **interpolation**.
- `path.module` is the folder this file lives in.
- `random_pet.name.id` is "the `id` attribute of the resource `random_pet.name`".

Because `greeting` uses `random_pet.name.id`, Terraform knows: **build the pet first, then the file**. You never write the order. It is worked out from references. This is called the **dependency graph**.

## 🧩 Concept 5: Outputs

```hcl
output "pet_name" {
  value = random_pet.name.id
}
```

After `apply`, Terraform prints `pet_name = "happy-otter"`. Outputs are how you read results. Module 06 covers them fully.

## 🧩 Concept 6: File layout

Terraform reads **all `.tf` files in a folder together**. File names do not matter to Terraform, only to humans. A common split:

```
main.tf        the resources
variables.tf   inputs (module 05)
outputs.tf     outputs (module 06)
versions.tf    terraform and provider versions
```

Here we keep one `main.tf` since it is small.

## 🧪 Hands-on

**1. Go to the folder and check Terraform.**

```bash
cd terraform-tutorial/02-install-and-first-config
terraform version
```

✅ You should see a version line.

**2. Format and validate before you run anything.**

```bash
terraform fmt
terraform init
terraform validate
```

✅ `fmt` prints nothing if code is already tidy. `validate` prints `Success! The configuration is valid.`

**3. Plan.**

```bash
terraform plan
```

✅ You should see `Plan: 2 to add, 0 to change, 0 to destroy.` and `random_pet.name` plus `local_file.greeting` listed. Parts shown as `(known after apply)` are values Terraform can only learn after creating things.

**4. Apply.**

```bash
terraform apply
```

Type `yes`.

✅ You should see `Apply complete! Resources: 2 added`, then outputs like:

```
file_path = "./greeting-happy-otter.txt"
pet_name  = "happy-otter"
```

(Your pet name will be different.)

**5. Read the file.**

```bash
ls
cat greeting-*.txt
```

✅ You should see `Hello from Terraform, I am <your-pet-name>!`

**6. Look at what Terraform knows.**

```bash
terraform output
terraform state list
```

✅ `output` shows the two outputs. `state list` shows `local_file.greeting` and `random_pet.name`.

**What just happened?** Terraform read `main.tf`, built a graph (pet first, file second), created both, and saved them in `terraform.tfstate`. The random name was chosen once and **saved**, so later applies keep the same name instead of picking a new one.

**7. Change something.** Edit `content` in `main.tf` (for example change `Hello` to `Hi`), then:

```bash
terraform apply
```

✅ You should see `1 to add, 0 to change, 1 to destroy` or `~ update`, only for the file. The pet is untouched.

## 🧹 Clean up

```bash
terraform destroy
rm -rf .terraform .terraform.lock.hcl terraform.tfstate terraform.tfstate.backup
```

✅ You should see `Destroy complete! Resources: 2 destroyed.`

## ⚠️ Common mistakes

- **`command not found: terraform`.** Open a new terminal, or re-run the brew install. Check `which terraform`.
- **Forgetting `terraform init`** after adding a new provider. Error: `Inconsistent dependency lock file` or `provider not installed`.
- **Typo in a reference**, like `random_pet.nam.id`. Error: `Reference to undeclared resource`.
- **Putting two resources with the same type and name.** Error: `Duplicate resource`.
- **Editing `.tfstate` by hand.** Never. Use Terraform commands (module 12).
- **Skipping the quotes** around strings. `filename = hello.txt` fails. Use `"hello.txt"`.

## ✅ Check yourself

1. Which command installs Terraform on macOS with Homebrew?
2. What does `version = "~> 2.5"` allow?
3. In `random_pet.name.id`, what are the three parts?
4. How does Terraform know to create `random_pet` before `local_file`?
5. Do `.tf` file names matter to Terraform?

<details>
<summary>Answers</summary>

1. `brew tap hashicorp/tap` then `brew install hashicorp/tap/terraform`.
2. Any 2.x version from 2.5 up, but not 3.0.
3. Resource type (`random_pet`), local name (`name`), attribute (`id`).
4. The file refers to `random_pet.name.id`, so Terraform sees the dependency.
5. No. It reads all `.tf` files in the folder as one config.

</details>

## 📚 Official docs

- [Install Terraform](https://developer.hashicorp.com/terraform/install)
- [Terraform language: resources](https://developer.hashicorp.com/terraform/language/resources/syntax)
- [Version constraints](https://developer.hashicorp.com/terraform/language/expressions/version-constraints)
- [random provider](https://registry.terraform.io/providers/hashicorp/random/latest/docs)
- [local provider](https://registry.terraform.io/providers/hashicorp/local/latest/docs)

**Next:** [03 – Core workflow: init, plan, apply, destroy](../03-core-workflow-init-plan-apply-destroy/Readme.md)

