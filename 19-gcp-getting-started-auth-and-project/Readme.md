# GCP: Getting Started, Auth and Project  🏗️

Time to leave your laptop. This module connects Terraform to Google Cloud (GCP), safely, and proves the connection with read-only steps.

## 🧠 The big idea (real-world analogy)

Think of **entering an office building**.

- The **building** is Google Cloud. The **floor you rent** is your **project**.
- You need a **badge** to get in (authentication). Without it, the guard says no.
- Even with a badge, some doors are locked for you (permissions, called IAM roles).
- Some machines in the building are switched off until someone turns them on (APIs).

| Real world | Terraform / GCP |
|---|---|
| The building | Google Cloud |
| Your rented floor | A GCP **project** |
| Your badge | **Application Default Credentials (ADC)** |
| Which doors your badge opens | **IAM roles** |
| Switching on a machine in the building | **Enabling an API** |
| Reception that checks your badge | The Terraform **google provider** |

> ⚠️ **Where the analogy breaks:** a badge is a plastic card in your pocket. ADC is a small file on your disk that the provider finds on its own. Keep it private like a key, and never copy it into your code.

## 🤔 Why do we need this?

Without a proper setup you will meet three confusing errors:

- `could not find default credentials` (no badge).
- `403 Permission denied` (badge, but wrong doors).
- `API has not been used in project ... before or it is disabled` (machine not switched on).

Also, if you write a project ID inside every file, you cannot reuse the code in another project. A **variable** solves that.

## ⚡ In one minute

- A **project** is the box that holds all your GCP resources and bills.
- Authenticate with `gcloud auth application-default login`. Terraform reads that login automatically.
- Never put keys or passwords in `.tf` files. The provider needs only `project` and `region`.
- Pass the project ID as a variable: `project_id`.
- Many GCP services are off by default. Use `google_project_service` to switch them on.
- `data` blocks let you read facts about your project without changing anything.

## 🧱 What you will build

A read-only "hello GCP" configuration:

```
provider "google" (project + region)
      │
      ├── data "google_project"        → reads your project number and name
      ├── google_project_service       → turns on the Compute API (free)
      └── data "google_compute_zones"  → lists the zones in your region
```

## 📖 Words you'll see

- **Project**: a container for resources, billing and permissions in GCP.
- **Project ID**: the unique text name, like `my-sandbox-123`. Terraform uses this.
- **Project number**: a unique number for the same project. Different from the ID.
- **Region / zone**: a region is a place (`us-central1`). A zone is a data center area inside it (`us-central1-a`).
- **ADC**: Application Default Credentials. A login that tools on your machine can find.
- **IAM**: Identity and Access Management. Who can do what.
- **API**: a Google service switch. `compute.googleapis.com` is the Compute Engine API.
- **gcloud**: Google's command-line tool.

## 🛠️ Before you start

- Terraform installed.
- `gcloud` installed (`gcloud version`). Install from the Google Cloud docs if missing.
- A GCP **sandbox project** you are allowed to use.
- Your account needs a role that can enable APIs, such as **Editor** or **Owner**, in the sandbox.
- **Cost: free.** Enabling an API and reading data costs nothing.

> 🔐 Never create a service account key file for this tutorial. ADC with your own login is safer and enough.

## 🔧 Concept 1: the provider block

```hcl
provider "google" {
  project = var.project_id
  region  = var.region
}
```

- `provider "google"` configures the Google plugin.
- `project` is the default project for every resource.
- `region` is the default region.
- There are **no credentials here**. The provider finds your ADC on its own.

The version is pinned in `versions.tf`:

```hcl
required_providers {
  google = {
    source  = "hashicorp/google"
    version = "~> 6.0"
  }
}
```

`~> 6.0` means "any 6.x version, but not 7". You get fixes without surprise breaking changes.

## 🔧 Concept 2: variables for project and region

```hcl
variable "project_id" {
  description = "Your GCP sandbox project ID."
  type        = string
}

variable "region" {
  type    = string
  default = "us-central1"
}
```

- `project_id` has **no default**, so Terraform asks for it. Nothing is hardcoded.
- `region` has a default, which you can override.

## 🔧 Concept 3: how authentication works

The provider looks for credentials in this order (simplified):

1. A key file named in the `GOOGLE_APPLICATION_CREDENTIALS` variable.
2. ADC created by `gcloud auth application-default login`.
3. The identity of the machine itself, if Terraform runs on Google Cloud.

For learning, use option 2:

```bash
gcloud auth login                              # logs the gcloud tool in
gcloud auth application-default login          # logs libraries (Terraform) in
gcloud config set project YOUR_PROJECT_ID      # default project for gcloud
```

Two logins exist on purpose. `gcloud auth login` is for the **gcloud** command. `application-default login` is for **programs like Terraform**.

In real teams, CI uses short-lived tokens or service account impersonation instead of key files. Module 25 touches this.

## 🔧 Concept 4: data sources, read-only

```hcl
data "google_project" "this" {
  project_id = var.project_id
}
```

- A `data` block reads something that already exists.
- It creates nothing and changes nothing.
- You read the result as `data.google_project.this.number`.

## 🔧 Concept 5: enabling an API

```hcl
resource "google_project_service" "compute" {
  project            = var.project_id
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}
```

- `service` is the API name.
- `disable_on_destroy = false` means: when you run `terraform destroy`, leave the API on.
- This matters because other things in the project may need the same API. Turning it off could break them.

Then we use it:

```hcl
data "google_compute_zones" "available" {
  project    = var.project_id
  region     = var.region
  depends_on = [google_project_service.compute]
}
```

- `depends_on` makes Terraform enable the API **before** listing zones.

## 🔧 Concept 6: giving the project ID safely

Pick one of these ways:

```bash
terraform plan -var "project_id=my-sandbox-123"
```

```bash
export TF_VAR_project_id="my-sandbox-123"
```

Or a variable file named `terraform.tfvars`:

```
project_id = "my-sandbox-123"
```

A project ID is not a secret, but keep your own variable file out of git if it holds company details. The `.gitignore` in this folder ignores state only, so add your variable file to it if you create one.

## 🧪 Hands-on

Work inside `19-gcp-getting-started-auth-and-project`.

**Step 1. Log in.**

```bash
gcloud auth application-default login
```

A browser window opens. Sign in and allow access.

✅ You should see `Credentials saved to file: ...`.

**Step 2. Set your project in a shell variable.**

```bash
export TF_VAR_project_id="YOUR_PROJECT_ID"
gcloud config set project "$TF_VAR_project_id"
```

✅ `Updated property [core/project].`

**Step 3. Initialize.**

```bash
terraform init
```

✅ `Installed hashicorp/google v6.x.x` and `Terraform has been successfully initialized!`

**Step 4. Plan.**

```bash
terraform plan
```

✅ The plan says `1 to add`: only the API enablement. The data blocks are read, not created.

**Step 5. Apply.**

```bash
terraform apply
```

Type `yes`.

✅ Outputs similar to:

```
project_name    = "..."
project_number  = "123456789012"
zones_in_region = ["us-central1-a", "us-central1-b", ...]
```

**Step 6. Check in gcloud.**

```bash
gcloud services list --enabled --filter="name:compute.googleapis.com"
```

✅ `compute.googleapis.com` is in the list.

**What just happened?** Terraform found your ADC login, called Google's APIs as you, switched on the Compute API, and read two pieces of information. The "badge" (ADC) never appeared in your code. The project ID came from a variable, so this same code works in any project.

## 🧹 Clean up

```bash
terraform destroy
```

✅ `Destroy complete! Resources: 1 destroyed.` Because of `disable_on_destroy = false`, the Compute API stays enabled in GCP. That is intended, and it costs nothing. If you want to turn it off yourself:

```bash
gcloud services disable compute.googleapis.com
```

## ⚠️ Common mistakes

- **Mixing up the project ID and the project name or number.** Terraform needs the **ID**.
- **Only running `gcloud auth login`.** Terraform needs `gcloud auth application-default login` too.
- **Hardcoding a project ID or putting a key in code.** Use a variable and ADC.
- **Forgetting to enable an API.** You get a `403` that mentions the API name.
- **Leaving `disable_on_destroy` at its default (true).** A destroy may switch off an API other things need.
- **Waiting too little after enabling an API.** Sometimes a new API takes a minute to be ready. Run apply again.
- **Using a wrong region name.** Use `gcloud compute regions list` to check.

## ✅ Check yourself

1. What is the difference between a project ID and a project number?
2. Which command gives Terraform its credentials?
3. Why do we not put credentials in the `provider` block?
4. What does `disable_on_destroy = false` do?
5. What is a `data` block for?

<details>
<summary>Answers</summary>

1. The ID is a unique text name you choose (or Google generates). The number is a unique number Google assigns. Terraform uses the ID.
2. `gcloud auth application-default login`.
3. Credentials in code get committed and leaked. ADC keeps the secret outside the code.
4. It leaves the API enabled when you run `terraform destroy`.
5. It reads facts about something that already exists, without creating or changing it.

</details>

## 📚 Official docs

- [Google provider: getting started](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/getting_started)
- [Google provider configuration reference](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/provider_reference)
- [google_project data source](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/project)
- [google_project_service resource](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/google_project_service)
- [Provider requirements and versions](https://developer.hashicorp.com/terraform/language/providers/requirements)

**Next:** [20 – GCP: VPC, subnets and firewall](../20-gcp-vpc-subnets-firewall/Readme.md)
