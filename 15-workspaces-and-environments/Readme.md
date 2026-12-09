# Workspaces and Environments  🏗️

## 🧠 The big idea (real-world analogy)

Think of **one cookbook, several kitchens**. The recipe is the same. But you cook in the home kitchen for practice (dev) and in the restaurant kitchen for paying guests (prod). Each kitchen has its own fridge. Food in one fridge never mixes with the other.

| Analogy | Terraform term |
|---|---|
| The one cookbook | **Your `.tf` code** |
| Each kitchen | **Workspace** (or a separate folder) |
| Each kitchen's fridge | **That workspace's state file** |
| "Home kitchen" vs "restaurant" | `dev` vs `prod` **environments** |
| Quantity on the order slip | **Variable values** per environment |

> 💡 **Where the analogy breaks:** kitchens are in different buildings and separated by walls. Workspaces share the **same code, same backend and same credentials**. They are separated only by their state file. That is a weak wall, so for strongly separated environments (real prod), many teams prefer separate folders or projects.

## 🤔 Why do we need this?

You want a `dev` copy and a `prod` copy of the same setup.

- If both use the same state, applying `dev` would try to **change or destroy `prod`**.
- Copy-pasting the whole folder per environment means bugs get fixed in one place and not the other.

You need the same code to create **separate sets of resources**, each with its own memory.

## ⚡ In one minute

- A **workspace** is a named, separate **state** for the same configuration.
- Every folder starts with a workspace called `default`.
- `terraform workspace new dev` creates and switches to `dev`.
- Inside code, `terraform.workspace` gives you the current name.
- Different values per environment come from **variables** (`-var` or a `.tfvars` file).
- Workspaces are good for **short-lived, similar copies**. For real prod isolation, use **separate folders/projects** with separate backends.

## 🧱 What you will build

One config that makes pretend "servers" (small files). You will create two workspaces.

```text
workspace "dev"   (1 server)   ->  out/dev-server-0.txt
workspace "prod"  (3 servers)  ->  out/prod-server-0.txt, -1, -2
                                   (each workspace has its own state)

terraform.tfstate.d/
├── dev/terraform.tfstate
└── prod/terraform.tfstate
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| Workspace | A named copy of state for one config |
| `default` | The workspace every folder starts with (it cannot be deleted) |
| `terraform.workspace` | A built-in value holding the current workspace name |
| Environment | A stage of your system: dev, staging, prod |
| `.tfvars` file | A file that holds variable values |

## 🛠️ Before you start

- Finish modules 05 and 11.
- Uses only the `local` provider. **It is free**, no cloud account.
- Work inside `15-workspaces-and-environments`.

---

# Workspace commands

```bash
terraform workspace list          # show all, * marks the current one
terraform workspace show          # print the current name
terraform workspace new dev       # create AND switch to dev
terraform workspace select prod   # switch to an existing one
terraform workspace delete dev    # delete (must be empty and not current)
```

With local state, each workspace's state lives in `terraform.tfstate.d/<name>/`. With a remote backend such as GCS, it becomes `<prefix>/<name>.tfstate`.

---

# Using the workspace name in code

```hcl
locals {
  env = terraform.workspace

  sizes = {
    default = "small"
    dev     = "small"
    prod    = "large"
  }
  size = lookup(local.sizes, local.env, "small")
}

resource "local_file" "server" {
  count    = var.instance_count
  filename = "${path.module}/out/${local.env}-server-${count.index}.txt"
  content  = "env=${local.env} size=${local.size}\n"
}
```

What each part does:

- `terraform.workspace` is the current workspace name, as a string.
- `sizes` is a map from workspace name to size.
- `lookup(map, key, fallback)` reads a key and uses `"small"` if the key is missing. This stops a typo workspace name from crashing the plan.
- The file name includes the environment, so `dev` and `prod` never write the same file.
- `count` repeats the resource `instance_count` times. `count.index` is 0, 1, 2 ...

> 💡 **Important:** the file name must include the environment. If it did not, `dev` and `prod` would fight over the same real file, even though their states are separate.

---

# Different values per environment

A common way is one variable file per environment, chosen at run time:

```bash
terraform apply -var-file=dev.tfvars
terraform apply -var-file=prod.tfvars
```

Each file might hold `instance_count = 1` or `instance_count = 3`. In this tutorial we pass the value on the command line with `-var` so there is nothing to create first:

```bash
terraform apply -var="instance_count=3"
```

Both ways set the same variable. For real projects, files are tidier and can be reviewed in Git. Do **not** put secrets in `.tfvars` files you commit.

---

# Workspaces vs separate folders

| | Workspaces | Separate folders / backends |
|---|---|---|
| Same code | Yes, one copy | Shared via modules |
| Separate state | Yes | Yes |
| Separate credentials/projects | No (same ones) | Yes, easy |
| Risk of applying to the wrong env | **Higher** (easy to forget which is selected) | Lower |
| Good for | Short-lived copies, feature tests | Long-lived dev / staging / prod |

Rule of thumb: **workspaces for temporary copies, folders (plus modules) for real environments.**

---

## 🧪 Hands-on

**1. Initialise and look at the default workspace.**

```bash
cd terraform-tutorial/15-workspaces-and-environments
terraform init
terraform workspace show
```

✅ You should see `default`.

**2. Create a `dev` workspace.**

```bash
terraform workspace new dev
```

✅ You should see `Created and switched to workspace "dev"!`

**3. Apply with one server.**

```bash
terraform apply -var="instance_count=1"
```

Type `yes`.

✅ You should see `Apply complete! Resources: 1 added.` and `workspace = "dev"`. Check:

```bash
ls out
cat out/dev-server-0.txt
```

✅ You should see `dev-server-0.txt` with `env=dev size=small`.

**4. Create a `prod` workspace and apply three servers.**

```bash
terraform workspace new prod
terraform apply -var="instance_count=3"
```

Type `yes`.

✅ You should see `Resources: 3 added.` Then:

```bash
ls out
cat out/prod-server-0.txt
```

✅ You should see four files in total. `prod-server-0.txt` says `env=prod size=large`.

> **What just happened?** `prod` started with an **empty** state, so Terraform did not touch the `dev` file. The code is the same, but each workspace has its own memory.

**5. Prove the states are separate.**

```bash
terraform state list
terraform workspace select dev
terraform state list
ls terraform.tfstate.d
```

✅ You should see three `local_file.server[...]` entries in `prod`, one in `dev`, and folders `dev` and `prod` under `terraform.tfstate.d`.

**6. Plan in dev and see no changes.**

```bash
terraform plan -var="instance_count=1"
```

✅ You should see `No changes.`

## 🧹 Clean up

You must destroy **inside each workspace** before deleting it.

```bash
terraform workspace select dev
terraform destroy -var="instance_count=1"
terraform workspace select prod
terraform destroy -var="instance_count=3"
terraform workspace select default
terraform workspace delete dev
terraform workspace delete prod
rm -rf out terraform.tfstate.d
```

✅ You should see `Destroy complete!` twice and both workspaces deleted.

## ⚠️ Common mistakes

- **Forgetting which workspace is selected** and applying to prod. Run `terraform workspace show` before every apply, or show it in your shell prompt.
- **Not putting the environment in resource names.** Two workspaces then collide on the same real resource (for example one bucket name).
- **Deleting a workspace that still has resources.** Terraform refuses, and if forced you leave orphans. Destroy first.
- **Assuming workspaces give strong isolation.** They share code, backend and credentials.
- **Using workspaces for a long-lived prod.** Prefer separate folders or projects.
- **Committing `terraform.tfstate.d/`.** Add it to `.gitignore`.

## ✅ Check yourself

1. What is a Terraform workspace?
2. Which workspace do you start in?
3. How do you read the current workspace name in code?
4. Why must the resource name include the environment?
5. Name one reason to prefer separate folders over workspaces for prod.
6. Why can you not delete a workspace you are currently in?

<details>
<summary>Answers</summary>

1. A separate state for the same configuration, with its own name.
2. `default`.
3. `terraform.workspace`.
4. Real-world names (files, buckets) are shared. Without the environment in the name, two workspaces would try to own the same real thing.
5. Stronger isolation: separate state, backend, credentials and access, and less risk of applying to the wrong environment.
6. Terraform needs a selected workspace to work in, so you must switch away first.

</details>

## 📚 Official docs

- [Workspaces](https://developer.hashicorp.com/terraform/language/state/workspaces)
- [terraform workspace commands](https://developer.hashicorp.com/terraform/cli/commands/workspace)
- [Input variables and var files](https://developer.hashicorp.com/terraform/language/values/variables)
- [The count meta-argument](https://developer.hashicorp.com/terraform/language/meta-arguments/count)
- [local_file resource](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/file)

**Next:** [16 – Built-in functions](../16-built-in-functions/Readme.md)
