# Capstone: A Three-Tier Setup on GCP  🏗️

Time to combine everything. You will wire a **network**, **web servers** and a **storage bucket** together using three small local modules and one root config. This is a mini version of a real project.

> 💰 **Cost warning:** this module creates real, billable resources (2 small VMs with public IPs, a bucket, disks). It costs roughly a few cents per hour. **Destroy it as soon as you finish.** Use only your sandbox project.

## 🧠 The big idea (real-world analogy)

Think of **building a small shop**.

- First you need the **land and fences** (network, firewall).
- Then the **staff** who serve customers (web servers).
- Then the **stock room** (storage bucket).
- A **site manager** (the root config) decides how the three parts connect and hands each team the details it needs.

| Shop | Terraform |
| --- | --- |
| Land, fence, gates | `modules/network`: VPC, subnet, firewall rules |
| Staff team | `modules/compute`: template, instance group, health check, service account |
| Stock room | `modules/storage`: bucket and a sample file |
| Site manager | Root `main.tf`: calls the modules and passes outputs between them |
| Staff key to the stock room | `google_storage_bucket_iam_member` |

> ⚠️ **Where the analogy breaks:** real land does not vanish when you stop paying. `terraform destroy` deletes everything, including the data in the bucket (`force_destroy = true` in this sandbox).

## 🤔 Why do we need this?

Single files are fine for one resource. Real systems have many parts that depend on each other. The pain without structure:

- One giant `main.tf` nobody dares to edit.
- Copy-pasting the network for each environment.
- No clear way to see what feeds what.

Modules fix this: each piece has **inputs** (variables) and **outputs**, and the root connects them.

## ⚡ In one minute

- Three modules: `network`, `compute`, `storage`. Each has `variables.tf`, `main.tf`, `outputs.tf`, `versions.tf`.
- The root passes one module's **output** into another module's **input** (`module.network.subnet_id` goes into `compute`).
- Terraform works out the order itself from those references. No manual ordering.
- Port 80 is open only to `web_cidr` (your own IP). SSH goes only through Google's IAP tunnel.
- The VMs use their own service account that can only read this bucket.
- Everything is labelled the same way (module 26).

## 🧱 What you will build

```
                 You (web_cidr, port 80)
                          │
                 ┌────────▼─────────┐
                 │  Firewall rules  │      modules/network
                 │  VPC + subnet    │
                 └────────┬─────────┘
                          │
                 ┌────────▼─────────┐
                 │ Instance group   │      modules/compute
                 │ (2 x e2-micro,   │
                 │  nginx, health   │
                 │  check)          │
                 └────────┬─────────┘
                          │ read only (IAM)
                 ┌────────▼─────────┐
                 │  Storage bucket  │      modules/storage
                 └──────────────────┘
```

```
27-capstone-three-tier-on-gcp/
├── versions.tf  variables.tf  main.tf  outputs.tf     the root ("site manager")
└── modules/
    ├── network/   main.tf variables.tf outputs.tf versions.tf
    ├── compute/   main.tf variables.tf outputs.tf versions.tf
    └── storage/   main.tf variables.tf outputs.tf versions.tf
```

**Time: 60 min | Cost: small, destroy at the end**

## 📖 Words you'll see

- **Root module**: the folder you run Terraform in.
- **Child module**: a folder called from the root with a `module` block.
- **Instance template**: a recipe for how to make a VM.
- **Managed instance group (MIG)**: keeps N copies of a VM running and replaces broken ones.
- **Health check**: a regular test ("does port 80 answer?") that decides if a VM is healthy.
- **IAP (Identity-Aware Proxy)**: Google's way to SSH to a VM through a login check, without opening port 22 to the world.
- **Network tag**: a label on a VM that firewall rules can target.

## 🛠️ Before you start

- Modules 13 (modules), 19 to 22 (GCP basics, VPC, compute, storage).
- `gcloud auth application-default login` done, and these APIs enabled:

  ```bash
  gcloud services enable compute.googleapis.com storage.googleapis.com iam.googleapis.com --project YOUR_PROJECT_ID
  ```

- Your public IP address (to open port 80 only to yourself):

  ```bash
  curl -s https://api.ipify.org
  ```

- **Cost:** small. Destroy when done.

## 🧩 Part 1: the network module

```hcl
resource "google_compute_network" "main" {
  name                    = "${var.name_prefix}-vpc"
  auto_create_subnetworks = false
}
```

- Makes the VPC. `auto_create_subnetworks = false` means we create our own subnet, so we control the IP range.

```hcl
resource "google_compute_firewall" "allow_http" {
  name          = "${var.name_prefix}-allow-http"
  network       = google_compute_network.main.name
  direction     = "INGRESS"
  source_ranges = [var.web_cidr]
  target_tags   = [local.web_tag]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}
```

- `INGRESS` means traffic coming in.
- `source_ranges` limits who may connect. It is **your IP only**, never `0.0.0.0/0`.
- `target_tags` means the rule applies only to VMs with the web tag.
- Two more rules allow Google's health checkers on port 80 and IAP on port 22.

The module exposes `network_id`, `subnet_id`, `network_name` and `web_tag` as outputs.

## 🖥️ Part 2: the compute module

```hcl
resource "google_service_account" "web" { ... }
```

- A dedicated robot identity for the VMs, instead of the powerful default one.

```hcl
resource "google_compute_instance_template" "web" {
  name_prefix  = "${var.name_prefix}-web-"
  machine_type = var.machine_type
  tags         = [var.network_tag]
  ...
  metadata_startup_script = <<-EOT
    apt-get install -y nginx
    echo "<h1>$(hostname)</h1>" > /var/www/html/index.html
  EOT

  lifecycle {
    create_before_destroy = true
  }
}
```

- The template describes the VM: size, image, network, tag, service account.
- The startup script installs nginx when the VM boots and writes a page showing its own name.
- Templates cannot be edited in place. `name_prefix` plus `create_before_destroy` lets Terraform create the new template first, then remove the old one.

```hcl
resource "google_compute_instance_group_manager" "web" {
  base_instance_name = "${var.name_prefix}-web"
  zone               = var.zone
  target_size        = var.instance_count

  version {
    instance_template = google_compute_instance_template.web.id
  }
  auto_healing_policies {
    health_check      = google_compute_health_check.web.id
    initial_delay_sec = 120
  }
}
```

- Keeps `instance_count` VMs running from the template.
- Auto-healing recreates a VM when the health check fails. `initial_delay_sec` gives a new VM time to install nginx before checks begin.

## 🪣 Part 3: the storage module

```hcl
resource "google_storage_bucket" "assets" {
  name                        = var.bucket_name
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true
  labels                      = var.labels
}
```

- Bucket names are global, so the root adds a random suffix (`random_id`).
- `public_access_prevention = "enforced"` stops anyone from making it public by mistake.
- `force_destroy = true` is for the sandbox only. It lets `destroy` delete a bucket that still has files. Remove it for real data.

## 🔌 Part 4: wiring it together (the root)

```hcl
module "network" {
  source      = "./modules/network"
  name_prefix = local.name_prefix
  region      = var.region
  web_cidr    = var.web_cidr
}

module "compute" {
  source     = "./modules/compute"
  network_id = module.network.network_id
  subnet_id  = module.network.subnet_id
  network_tag = module.network.web_tag
  bucket_name = module.storage.bucket_name
  ...
}
```

- `module.network.subnet_id` reads an **output** of the network module and feeds it to compute. This is how modules talk.
- Terraform sees compute needs network and storage, so it builds those first. You never write the order.

```hcl
resource "google_storage_bucket_iam_member" "web_can_read" {
  bucket = module.storage.bucket_name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${module.compute.service_account_email}"
}
```

- Joins the compute and storage modules: VMs may read objects, nothing more (least privilege).
- It lives in the root because it needs outputs from two modules.

## 🧪 Hands-on

1. Go to the folder and create your inputs file.

   ```bash
   cd terraform-tutorial/27-capstone-three-tier-on-gcp
   ```

   Create a file named `terraform.tfvars` with these lines (use your own values, and your IP with `/32`):

   ```
   project_id = "your-sandbox-project-id"
   web_cidr   = "203.0.113.5/32"
   ```

   ✅ You should see: the file exists with two lines.

2. Initialise and check the code.

   ```bash
   terraform init
   terraform fmt -check -recursive
   terraform validate
   ```

   ✅ You should see: `Terraform has been successfully initialized!` and `Success! The configuration is valid.`

3. Preview.

   ```bash
   terraform plan
   ```

   ✅ You should see: about `Plan: 13 to add, 0 to change, 0 to destroy.` (the exact number may differ slightly) and the list of resources: VPC, subnet, 3 firewalls, service account, template, health check, instance group, bucket, object, IAM binding, random id.

4. Create everything.

   ```bash
   terraform apply
   ```

   Type `yes`.

   ✅ You should see: `Apply complete!` and outputs `network_name`, `instance_group`, `bucket_name`, `find_web_ips`.

   **What just happened?** Terraform built the network first, then the bucket, then the service account, template and instance group, and finally the permission that links VMs to the bucket. It worked out the order from the references.

5. Find the web VM addresses by running the command from the `find_web_ips` output. Wait about 2 minutes after apply for nginx to install, then open one address.

   ```bash
   terraform output -raw find_web_ips
   curl http://VM_PUBLIC_IP
   ```

   ✅ You should see: an HTML page with the VM's name and the bucket name. (If it hangs, check that `web_cidr` is your current public IP.)

6. Look at what is inside the VMs' world.

   ```bash
   gcloud compute instance-groups managed list-instances capstone-dev-web-mig --zone us-central1-a
   gcloud storage ls gs://$(terraform output -raw bucket_name)
   ```

   ✅ You should see: 2 instances in `RUNNING` state and `hello.txt` in the bucket.

7. Test auto-healing. Delete one VM by hand and watch it come back:

   ```bash
   gcloud compute instances list --filter="name~capstone-dev-web" --format="value(name)"
   gcloud compute instances delete NAME_OF_ONE_VM --zone us-central1-a --quiet
   gcloud compute instance-groups managed list-instances capstone-dev-web-mig --zone us-central1-a
   ```

   ✅ You should see: a replacement VM appears so the group returns to 2.

8. Change the size of the group: set `instance_count = 3` in your inputs file and run `terraform plan`.

   ✅ You should see: `Plan: 0 to add, 1 to change, 0 to destroy.` (only the group's `target_size`).

## 🧹 Clean up

**Do this now to stop charges.**

```bash
terraform destroy
```

Type `yes`.

✅ You should see: `Destroy complete!`. Then check nothing is left:

```bash
gcloud compute instances list
gcloud compute networks list
```

Delete the local file you created (it holds your IP) if you like: `rm terraform.tfvars`, and `rm -rf .terraform`.

## ⚠️ Common mistakes

- **Leaving the capstone running.** Two VMs cost money every hour. Destroy it.
- **Opening port 80 to `0.0.0.0/0`.** Use your own `/32`. The validation only checks the format, not safety.
- **Wrong `web_cidr`.** Your IP changed (home Wi-Fi, VPN). The page times out. Update the value and apply again.
- **APIs not enabled.** Errors like `Compute Engine API has not been used`. Enable them and retry.
- **Opening the page too early.** nginx needs a minute or two to install after the VM boots.
- **Bucket name taken.** Bucket names are global. The random suffix usually avoids this.
- **Quota errors** for CPUs or IPs in a new project. Try another zone or ask for more quota.
- **Forgetting that `force_destroy = true` deletes data.** Fine in the sandbox, dangerous in real life.

## ✅ Check yourself

1. How does the compute module learn the subnet id?
2. Why does Terraform create the network before the instance group without being told?
3. Why does the root, not a child module, own the bucket IAM binding?
4. What is the job of the health check and `auto_healing_policies`?
5. Why use `create_before_destroy` on the instance template?
6. Which line of the config keeps your web servers from being open to the whole internet?

<details>
<summary>Answers</summary>

1. The root passes `module.network.subnet_id` (an output) into the compute module's `subnet_id` variable.
2. It builds a dependency graph from references. Compute refers to network outputs, so network comes first.
3. It needs values from two modules (the bucket name and the service account email). The root is where modules are joined.
4. The health check tests port 80. If a VM fails, auto-healing replaces it.
5. A template cannot be changed in place. Creating the new one before deleting the old one avoids a gap where the group points at nothing.
6. `source_ranges = [var.web_cidr]` on the firewall rule, with `web_cidr` set to your own IP.

</details>

## 📚 Official docs

- [Modules overview](https://developer.hashicorp.com/terraform/language/modules)
- [google_compute_instance_group_manager](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance_group_manager)
- [google_compute_instance_template](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance_template)
- [google_compute_firewall](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall)
- [google_storage_bucket](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket)
- [random_id](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/id)

**Next:** [28 – Terraform interview questions](../28-terraform-interview-questions/Readme.md)
