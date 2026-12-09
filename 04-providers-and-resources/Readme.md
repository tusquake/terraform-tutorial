# Providers and Resources  🏗️

Terraform alone knows nothing about Google Cloud, files or random numbers. **Providers** teach it. **Resources** are the actual things you create with them. In this module you learn both, run a local example, and read a first Google Cloud example (without applying it).

## 🧠 The big idea (real-world analogy)

Think of **a universal TV remote and device codes**.

- The remote (Terraform) has the same buttons for everything.
- To control a Sony TV or a Samsung soundbar, you load the right **code list** (provider).
- Then each button press (a resource block) does something real on that device.

| Remote world | Terraform world |
|---|---|
| Universal remote | `terraform` program |
| Device code list | Provider (`google`, `random`, `local`) |
| One device you control | One resource |
| Remote settings (which room) | `provider` block (project, region) |

> ⚠️ **Where the analogy breaks:** a remote button only fires a signal. A Terraform resource is **tracked in state**, so Terraform remembers it, updates it, and can delete it later.

## 🤔 Why do we need this?

Cloud platforms each have their own API (their own language). Without providers, Terraform would need to know every API itself. Providers keep Terraform small: **one engine, thousands of plug-ins**. You learn one workflow and use it for Google, AWS, Kubernetes, GitHub and more.

## ⚡ In one minute

- A **provider** is a plug-in downloaded from the Terraform Registry.
- You declare it in `required_providers` with a `source` and a pinned `version`.
- A **`provider` block** sets its settings (for Google: project and region).
- A **`resource`** block creates one thing: `resource "TYPE" "NAME" { ... }`.
- Resource type names start with the provider name: `google_storage_bucket` belongs to `google`.
- An **alias** lets you use two copies of one provider (for example two regions).
- A **`data`** block *reads* existing things instead of creating them (module 07).

## 🧱 What you will build

A **local** example you can run (free), plus a **Google Cloud** example to read.

```
 04-providers-and-resources/
 ├── versions.tf   providers pinned
 ├── main.tf       random_id, random_password, local_file (+ alias)
 └── gcp-example/  google provider and a bucket (read only, do not apply)
```

**Time: 30 min | Cost: free** for the local part. The `gcp-example` is only read and validated here. If you ever apply it, a bucket costs almost nothing, but **destroy it at the end**.

## 📖 Words you'll see

- **Provider:** plug-in for one platform.
- **Registry:** the public store for providers at registry.terraform.io.
- **Source address:** `namespace/name`, like `hashicorp/google`.
- **Resource type:** the kind of thing, like `google_storage_bucket`.
- **Local name:** your nickname for a resource.
- **Argument / attribute:** settings you give / values you get back.
- **Alias:** an extra named configuration of the same provider.
- **Meta-argument:** special arguments every resource accepts, like `provider`, `count`, `depends_on`.

## 🛠️ Before you start

- Terraform installed.
- For the GCP example (reading only): your sandbox project id. You will pass it as a variable. **Never hardcode a project id in code.**
- Real GCP authentication is covered in module 19. Until then, do not apply the Google example.

## 🧩 Concept 1: Declaring and pinning providers

```hcl
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}
```

- `google =` is the local name you use inside this config.
- `source` is `namespace/type` on the Registry. `hashicorp/google` is the official Google provider.
- `version = "~> 6.0"` allows 6.x updates, but not 7.0.

**Why pin?** A new major version can rename or remove settings. Pinning keeps your plan the same tomorrow as today. `.terraform.lock.hcl` then pins the *exact* version chosen.

Pinning styles:

| Constraint | Meaning |
|---|---|
| `= 6.1.0` | exactly this one |
| `>= 6.0` | this or newer (risky) |
| `~> 6.0` | 6.0 up to but not including 7.0 |
| `~> 6.1.0` | 6.1.x only |

## 🧩 Concept 2: The `provider` block

```hcl
provider "google" {
  project = var.project_id
  region  = var.region
}
```

- Sets defaults used by every Google resource in this config.
- `project` is which GCP project to build in.
- `region` is the default location.
- `var.project_id` reads a variable, so **no ids are hardcoded**.

Providers that need no settings (`random`, `local`) can skip the block. Credentials never go in this block in plain text. Module 19 shows safe authentication.

## 🧩 Concept 3: Resources

```hcl
resource "google_storage_bucket" "demo" {
  name                        = "${var.project_id}-tf-demo-bucket"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true
}
```

- `google_storage_bucket` is the type. Look it up in the Registry docs to see all arguments.
- `demo` is your local name. Its address is `google_storage_bucket.demo`.
- `name` must be **globally unique** across all of Google. Adding the project id helps.
- `uniform_bucket_level_access = true` turns on the simpler, safer permission model.
- `force_destroy = true` lets Terraform delete the bucket even if it has files. Fine for a sandbox. Dangerous in production.

How to read provider docs: open the resource page, then check **Argument Reference** (what you can set) and **Attribute Reference** (what you can read back). Some arguments are **Required**, others optional.

## 🧩 Concept 4: Arguments, attributes and references

- You *set* **arguments**: `length = 16`.
- You *read* **attributes**: `random_id.suffix.hex`.

```hcl
resource "random_id" "suffix" {
  byte_length = 4
}

resource "local_file" "report" {
  filename = "${path.module}/report-${random_id.suffix.hex}.txt"
  content  = "Suffix is ${random_id.suffix.hex}"
}
```

`byte_length` is an argument. `hex` is an attribute that exists only after the id is made. Terraform builds `random_id` first because `local_file` refers to it.

## 🧩 Concept 5: Provider aliases (two copies of one provider)

```hcl
provider "local" {
  alias = "second"
}

resource "local_file" "from_second_provider" {
  provider = local.second
  filename = "${path.module}/second.txt"
  content  = "I was made by the aliased provider.\n"
}
```

- `alias = "second"` creates a second named configuration.
- `provider = local.second` on a resource says "use that one".

Real use: two Google configs with different regions.

```hcl
provider "google" {
  alias  = "west"
  region = "us-west1"
}
```

Resources without `provider =` use the default (un-aliased) one.

## 🧩 Concept 6: Where do providers live on disk?

`terraform init` downloads them into `.terraform/providers/`. The lock file records the exact version and a checksum. Commit the lock file. Do not commit `.terraform/`.

## 🧪 Hands-on

### Part A: run the local example

**1. Enter the folder and initialize.**

```bash
cd terraform-tutorial/04-providers-and-resources
terraform init
```

✅ You should see `Installing hashicorp/random v3.x.x` and `Installing hashicorp/local v2.x.x`, then `Terraform has been successfully initialized!`

**2. Plan and apply.**

```bash
terraform plan
terraform apply
```

Type `yes`.

✅ You should see `Plan: 4 to add`, then `Apply complete! Resources: 4 added`.

**3. Look at the files.**

```bash
ls
cat report-*.txt
cat second.txt
```

✅ `report-xxxxxxxx.txt` has the random suffix and the password length (16). `second.txt` says it came from the aliased provider.

**4. See providers and state.**

```bash
terraform providers
terraform state list
```

✅ `providers` lists `hashicorp/random` and `hashicorp/local`. `state list` shows four resources.

**5. See the lock file.**

```bash
cat .terraform.lock.hcl
```

✅ You should see each provider with a `version` and some `hashes`.

**What just happened?** `init` read `required_providers` and downloaded two plug-ins. `apply` asked them to create four resources. `local_file.report` waited for `random_id.suffix`. The aliased provider made `second.txt`. All four are now in state.

### Part B: read the Google example (do not apply)

**6. Look at the code and validate it.**

```bash
cd gcp-example
cat main.tf
terraform init -backend=false
terraform validate
```

✅ You should see `Success! The configuration is valid.` Validation checks syntax only. It does **not** contact Google, so no login is needed. (It downloads the google provider, which is a few tens of MB.)

**7. See a plan only if you are ready.** Planning does contact Google, so it needs login from module 19. Skip until then. When ready, you would run:

```bash
terraform plan -var="project_id=YOUR_PROJECT_ID"
```

Replace `YOUR_PROJECT_ID` with your sandbox project id.

**What just happened?** `validate` proved the code is well formed and the arguments exist for provider 6.x. You met a real provider block, a variable for the project id, and a real resource, without spending anything.

## 🧹 Clean up

Local part:

```bash
cd terraform-tutorial/04-providers-and-resources
terraform destroy
rm -rf .terraform .terraform.lock.hcl terraform.tfstate terraform.tfstate.backup
```

✅ `Destroy complete! Resources: 4 destroyed.`

GCP example (validate only, nothing was created):

```bash
cd gcp-example
rm -rf .terraform .terraform.lock.hcl
```

If you did apply the GCP example later, run `terraform destroy -var="project_id=YOUR_PROJECT_ID"` first.

## ⚠️ Common mistakes

- **No version pin.** The provider upgrades and your plan changes. Always use `~>`.
- **Hardcoding the project id or credentials in `.tf` files.** Use variables and environment login. Never put keys in code.
- **Resource type with no matching provider** (`google_...` without declaring `google`). Error: `provider not found` or Terraform guesses `hashicorp/google`. Declare it.
- **Reusing the same local name** for two resources of one type. Error: `Duplicate resource`.
- **Globally taken bucket name.** Error `409: bucket already exists`. Add a unique part such as the project id.
- **Forgetting `provider = x.alias`** and wondering why the wrong region was used.
- **`force_destroy = true` in production.** It deletes bucket contents on destroy.

## ✅ Check yourself

1. What is a provider, in one sentence?
2. What does `version = "~> 6.0"` allow?
3. What is the difference between an argument and an attribute?
4. When do you need a provider alias?
5. Why does the example use `var.project_id` instead of the real id?
6. Does `terraform validate` contact Google?

<details>
<summary>Answers</summary>

1. A plug-in that lets Terraform manage resources on one platform.
2. Any 6.x version, from 6.0 up, but not 7.0.
3. You *set* arguments in your code. You *read* attributes that the resource gives back after it exists.
4. When you need two configurations of the same provider, such as two regions or two projects.
5. To keep ids out of code, so the same code works in any project and nothing sensitive is committed.
6. No. It only checks the code locally.

</details>

## 📚 Official docs

- [Providers overview](https://developer.hashicorp.com/terraform/language/providers)
- [Provider requirements](https://developer.hashicorp.com/terraform/language/providers/requirements)
- [Provider configuration and aliases](https://developer.hashicorp.com/terraform/language/providers/configuration)
- [Resources](https://developer.hashicorp.com/terraform/language/resources)
- [google provider](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
- [google_storage_bucket](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket)
- [random provider](https://registry.terraform.io/providers/hashicorp/random/latest/docs)

**Next:** [05 – Variables and tfvars](../05-variables-and-tfvars/Readme.md)

