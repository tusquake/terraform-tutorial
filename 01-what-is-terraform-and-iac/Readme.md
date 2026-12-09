# What is Terraform and Infrastructure as Code?  🏗️

In this module you learn **what Terraform is** and **why teams write their servers, networks and buckets as code** instead of clicking in a web console. You will also run a tiny, free example that creates a text file from code.

## 🧠 The big idea (real-world analogy)

Think about **baking a cake from a recipe card**.

- You can bake by feel: a bit of this, a bit of that. The cake is good once. Next time it tastes different.
- Or you write a **recipe card**. Anyone can follow it and get the same cake. You can keep the card, share it, and fix it when the cake is too sweet.

Infrastructure as Code (IaC) is the recipe card. Terraform is the **cook who reads the card and makes exactly that cake**.

| Kitchen | Terraform world |
|---|---|
| Recipe card | Your `.tf` files |
| The cook | The `terraform` program |
| The finished cake | Real things: VMs, networks, buckets |
| "Is the cake the same as the card?" check | `terraform plan` |
| Notebook of what was baked | The **state** file |

> ⚠️ **Where the analogy breaks:** a cake is eaten and gone. Real infrastructure **keeps running** and costs money until you remove it. Terraform also remembers what it built (state), and a recipe card does not.

## 🤔 Why do we need this?

Without IaC, people create cloud things by **clicking in a web console**. This causes real pain:

- **Nobody remembers what was clicked.** "Who made this firewall rule? Why?"
- **You cannot repeat it.** Building the same setup for `dev`, `staging` and `prod` means clicking three times, and the three will differ.
- **No review.** A teammate cannot check your clicks before they happen.
- **No history.** You cannot see what changed last Tuesday.
- **Slow disaster recovery.** If everything is lost, you rebuild from memory.

With IaC you write the setup in files. The files go in Git. You get **review, history, repeatability and speed**.

## ⚡ In one minute

- **Infrastructure** = servers, networks, databases, buckets, permissions.
- **IaC** = describing infrastructure in text files instead of clicking.
- **Terraform** is a free tool from HashiCorp that reads those files and makes the cloud match.
- You write **what you want** (declarative), not step-by-step commands. Terraform works out the steps.
- It works with many clouds (Google Cloud, AWS, Azure) and many other services, through plug-ins called **providers**.
- Core loop: **write, plan (preview), apply (do it), destroy (remove)**.

## 🧱 What you will build

A tiny example that writes one text file. No cloud, no cost.

```
  main.tf  ──►  terraform  ──►  hello-iac.txt
  (recipe)      (the cook)      (the cake)
```

**Time: 15 min | Cost: free**

## 📖 Words you'll see

- **IaC (Infrastructure as Code):** managing infrastructure with files of code.
- **Declarative:** you say *what* you want ("one bucket"), not *how* to build it.
- **Imperative:** you give *steps* ("create bucket, then set label"). Scripts are usually imperative.
- **Provider:** a plug-in that lets Terraform talk to one platform (Google, AWS, a local disk).
- **Resource:** one thing Terraform manages (one VM, one file).
- **State:** Terraform's notebook of what it has built.
- **HCL:** HashiCorp Configuration Language. The language of `.tf` files.

## 🛠️ Before you start

- A Mac terminal.
- Terraform installed. Check with:

```bash
terraform version
```

If that fails, do not worry. Module 02 shows how to install it. You can read this module first and come back.

**Cost: free.** This module only creates a file on your own computer.

## 🧩 Concept 1: Click-ops versus code

Two ways to make a storage bucket:

| | Console (click-ops) | IaC (Terraform) |
|---|---|---|
| How | Click through pages | Write a file, run a command |
| Repeatable | No | Yes |
| Reviewed by a teammate | No | Yes (pull request) |
| History | Hard to find | In Git |
| Delete everything later | Hunt through pages | `terraform destroy` |

## 🧩 Concept 2: Declarative, not step-by-step

A script says **how**:

```bash
gcloud storage buckets create gs://my-bucket
gcloud storage buckets update gs://my-bucket --versioning
```

If you run it twice, the second run **fails** because the bucket exists.

Terraform says **what**:

```hcl
resource "google_storage_bucket" "b" {
  name     = "my-bucket"
  location = "US"
}
```

Line by line:

- `resource` means "I want one thing to exist".
- `"google_storage_bucket"` is the **type** of thing.
- `"b"` is a **local nickname** so you can refer to it in your code.
- Inside `{ }` are the settings you want.

Run Terraform twice and the second run says "already correct, nothing to do". This property is called **idempotent** (safe to repeat).

## 🧩 Concept 3: How Terraform thinks

Terraform compares three things:

```
  Your code (.tf)      what you WANT
  State file           what Terraform BUILT before
  Real world           what EXISTS now
         │
         ▼
   It works out the difference, then shows a plan.
```

Then it makes only the changes needed.

## 🧩 Concept 4: The four everyday commands

| Command | What it does | Changes anything? |
|---|---|---|
| `terraform init` | Downloads the providers your code needs | No (only downloads) |
| `terraform plan` | Shows what would change | No |
| `terraform apply` | Makes the changes | Yes |
| `terraform destroy` | Removes everything Terraform built | Yes |

Module 03 goes deep on these.

## 🧩 Concept 5: Terraform versus other tools

- **Console / gcloud scripts:** manual or step-by-step. Fine for quick looks, weak for repeating.
- **Terraform:** declarative, many clouds, large community.
- **Kubernetes YAML:** also declarative, but only for things *inside* a Kubernetes cluster. Terraform often builds the cluster itself, and Kubernetes YAML fills it.
- **Ansible and similar:** mostly configure software *inside* machines. Terraform mostly creates the machines and cloud pieces.

> 💡 Good pairing: Terraform builds the GKE cluster, then `kubectl` and YAML deploy your apps onto it.

## 🧪 Hands-on

Folder: `terraform-tutorial/01-what-is-terraform-and-iac`. It already has a `main.tf`.

**1. Look at the code.**

```bash
cd terraform-tutorial/01-what-is-terraform-and-iac
cat main.tf
```

It has two parts. A `terraform { }` block says which provider to use. A `resource "local_file"` block says "I want a file named `hello-iac.txt` with this text".

**2. Initialize.** This downloads the `local` provider.

```bash
terraform init
```

✅ You should see `Terraform has been successfully initialized!`

**3. Preview.**

```bash
terraform plan
```

✅ You should see `Plan: 1 to add, 0 to change, 0 to destroy.` and a line like `# local_file.taste will be created`.

**4. Apply.**

```bash
terraform apply
```

Type `yes` when asked.

✅ You should see `Apply complete! Resources: 1 added, 0 changed, 0 destroyed.`

**5. Check the result.**

```bash
cat hello-iac.txt
```

✅ You should see: `I was created by code, not by clicking.`

**6. Run apply again.**

```bash
terraform apply
```

✅ You should see `No changes. Your infrastructure matches the configuration.`

**What just happened?** `init` downloaded the plug-in. `plan` compared your code with the real world and found no file yet. `apply` created it and wrote a **state file** (`terraform.tfstate`) to remember it. The second `apply` compared code, state and reality, found them equal, and did nothing. That "do nothing when already correct" behavior is the heart of IaC.

**7. Prove it fixes drift.** Delete the file by hand, then apply.

```bash
rm hello-iac.txt
terraform apply
```

✅ You should see `Plan: 1 to add`. Terraform notices the file is gone and makes it again.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`.

✅ You should see `Destroy complete! Resources: 1 destroyed.` The file is gone.

Then remove the downloaded plug-ins to keep the folder tidy:

```bash
rm -rf .terraform .terraform.lock.hcl terraform.tfstate terraform.tfstate.backup
```

## ⚠️ Common mistakes

- **Thinking Terraform is a script.** It is not. You describe the end result, not the steps.
- **Editing real things by hand** after Terraform made them. Terraform will later "fix" your manual change back. Change the code instead.
- **Committing state files to Git.** State can hold secrets. Add `*.tfstate` and `.terraform/` to `.gitignore`.
- **Forgetting `terraform init`** in a new folder. Nothing else works until you run it.
- **Believing `plan` changes things.** It never does. It only shows.

## ✅ Check yourself

1. In one sentence, what is Infrastructure as Code?
2. What is the difference between declarative and step-by-step (imperative)?
3. What does a **provider** do?
4. Which command changes nothing and only shows what would happen?
5. Why can you run `terraform apply` twice safely?

<details>
<summary>Answers</summary>

1. Managing servers, networks and other cloud things with text files instead of clicking.
2. Declarative says *what* you want at the end. Step-by-step says *how* to get there.
3. It is a plug-in that teaches Terraform how to talk to one platform, like Google Cloud.
4. `terraform plan`.
5. Terraform is idempotent: if reality already matches your code, the second run does nothing.

</details>

## 📚 Official docs

- [What is Terraform?](https://developer.hashicorp.com/terraform/intro)
- [Infrastructure as Code explained](https://developer.hashicorp.com/terraform/tutorials/aws-get-started/infrastructure-as-code)
- [Terraform language overview](https://developer.hashicorp.com/terraform/language)
- [local provider](https://registry.terraform.io/providers/hashicorp/local/latest/docs)

**Next:** [02 – Install and first config](../02-install-and-first-config/Readme.md)

