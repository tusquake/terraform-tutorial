# GCP: Compute Instance  🏗️

Now you create a real virtual machine (VM) in GCP with Terraform, log in to it safely, and learn which settings matter.

## 🧠 The big idea (real-world analogy)

Think of **renting a small office room**.

- You pick the room size (machine type) and what is already inside, like furniture (the boot image).
- You get a **keycard of its own** for the room, not the master key to the whole building (service account).
- The room has **no street door** (no public IP). You enter through a **security lobby** that checks who you are (IAP).
- Rent is charged **by the second** while the room exists.

| Real world | Terraform / GCP |
|---|---|
| The room | `google_compute_instance` |
| Room size | `machine_type` (`e2-micro`) |
| Furniture already inside | Boot image (`debian-12`) |
| Room's own keycard | A dedicated **service account** |
| Street door | Public IP (we skip it) |
| Security lobby | **IAP tunnel** |
| A note left in the room for the first person in | `metadata_startup_script` |

> ⚠️ **Where the analogy breaks:** you pay for a stopped VM's **disk** too, and for a running VM's CPU and memory. "Not using it" is not the same as "not paying". Destroy it when done.

## 🤔 Why do we need this?

Clicking in the console to create a VM works once. But you cannot repeat it exactly, review it, or undo it cleanly. Typical pains:

- "Which size did we use?" Nobody remembers.
- A VM was given the default service account, which can do too much.
- A VM got a public IP by mistake and is attacked within hours.

A VM in code is reviewable, repeatable and removable with one command.

## ⚡ In one minute

- `google_compute_instance` creates a VM. Key settings: `name`, `zone`, `machine_type`, `boot_disk`, `network_interface`.
- A VM needs a **network**. We build a tiny one in the same module so it works on its own.
- No `access_config` block means **no public IP**.
- Give the VM its **own service account** with few rights.
- Use **IAP** to SSH: `gcloud compute ssh --tunnel-through-iap`.
- `metadata_startup_script` runs a script when the VM boots.
- Changing the machine type needs a stop, so set `allow_stopping_for_update = true`.

## 🧱 What you will build

```
 you ──(IAP tunnel)──► [ firewall: ssh from 35.235.240.0/20 ] ──► VM tf-learning-vm
                                                                    e2-micro, debian-12
 VPC tf-vm-vpc / subnet 10.20.0.0/24            runs as service account tf-vm-sa
```

Six resources: API, network, subnet, firewall rule, service account, VM.

## 📖 Words you'll see

- **VM / instance**: a virtual computer in Google's data center.
- **Machine type**: size of the VM. `e2-micro` has 2 shared vCPUs and 1 GB RAM.
- **Boot disk / image**: the disk the VM starts from, and the operating system it holds.
- **Service account**: an identity for a machine or program, not a person.
- **Scopes**: an older way to limit what a VM's credentials can reach.
- **Metadata**: key-value data attached to a VM. The startup script lives here.
- **IAP**: Identity-Aware Proxy, a Google tunnel that lets you SSH without a public IP.

## 🛠️ Before you start

- Modules 19 and 20 done (ADC login, `project_id`).
- **Cost: small. An `e2-micro` plus 10 GB disk is a few cents per day. Destroy at the end.** If your sandbox is in the free tier, it may be free, but do not rely on it.
- Your user needs permission to use IAP tunnels. The `roles/iap.tunnelResourceAccessor` role is enough, and project Owners have it already.

## 🔧 Concept 1: the machine and its disk

```hcl
resource "google_compute_instance" "vm" {
  name         = "tf-learning-vm"
  zone         = var.zone
  machine_type = var.machine_type
  tags         = ["ssh-iap"]

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      type  = "pd-standard"
    }
  }
```

- `zone` is required. A VM lives in one zone, for example `us-central1-a`.
- `tags` connect the VM to the firewall rule that allows IAP SSH.
- `boot_disk` is the disk the VM starts from.
- `image = "debian-cloud/debian-12"` is "project/family-name": Google's public Debian 12 image.
- `size = 10` is 10 GB. `pd-standard` is the cheapest disk type.

## 🔧 Concept 2: network, with no public IP

```hcl
  network_interface {
    subnetwork = google_compute_subnetwork.main.id
    # No access_config block means: no public IP.
  }
```

- `network_interface` plugs the VM into a subnet.
- If you added an empty `access_config {}` block, GCP would give the VM a public IP. We leave it out for safety.
- Without a public IP the VM cannot reach the internet, but it can still be reached through IAP.

## 🔧 Concept 3: its own service account

```hcl
resource "google_service_account" "vm" {
  account_id   = "tf-vm-sa"
  display_name = "Service account for the tutorial VM"
}

  service_account {
    email  = google_service_account.vm.email
    scopes = ["cloud-platform"]
  }
```

- We create a new service account and **give it no roles**. It can do nothing in your project.
- If you do not set one, the VM uses the **default compute service account**, which usually has broad Editor rights. That is risky.
- `scopes = ["cloud-platform"]` is the modern pattern: let IAM roles on the service account decide the real limits.

## 🔧 Concept 4: startup script

```hcl
  metadata_startup_script = <<-EOT
    #!/bin/bash
    echo "hello from terraform" > /tmp/hello.txt
  EOT
```

- `<<-EOT ... EOT` is a multi-line string. The `-` lets you indent the text.
- GCP runs it as root every time the VM boots.
- It is the simple, clean alternative to the provisioners from module 17.
- Changing this text can force a restart or a replacement, so read the plan.

## 🔧 Concept 5: changing a running VM

```hcl
  allow_stopping_for_update = true
```

Some changes (like a bigger machine type) need the VM to be stopped. Without this line, Terraform refuses. With it, Terraform stops the VM, changes it, and starts it again.

## 🔧 Concept 6: outputs that help you

```hcl
output "ssh_command" {
  value = "gcloud compute ssh ${google_compute_instance.vm.name} --zone ${var.zone} --tunnel-through-iap --project ${var.project_id}"
}
```

The output builds the exact login command for you.

## 🧪 Hands-on

Work inside `21-gcp-compute-instance`.

**Step 1. Set the project and initialize.**

```bash
export TF_VAR_project_id="YOUR_PROJECT_ID"
terraform init
```

✅ `Terraform has been successfully initialized!`

**Step 2. Plan.**

```bash
terraform plan
```

✅ `Plan: 6 to add, 0 to change, 0 to destroy.`

**Step 3. Apply.**

```bash
terraform apply
```

Type `yes`.

✅ `Apply complete! Resources: 6 added.` and outputs: `instance_name`, `internal_ip` (a `10.20.0.x` address) and `ssh_command`.

**Step 4. Log in through IAP.**

```bash
$(terraform output -raw ssh_command)
```

The first time, gcloud may create an SSH key for you and ask for a passphrase. Press Enter to skip, or set one.

✅ You get a shell prompt like `yourname@tf-learning-vm:~$`.

**Step 5. Check the startup script ran.**

Inside the VM:

```bash
cat /tmp/hello.txt
exit
```

✅ `hello from terraform`.

**Step 6. Try changing the size.**

Back on your laptop:

```bash
terraform apply -var "machine_type=e2-small"
```

✅ The plan shows `~ machine_type` as an **update in place**. Terraform stops the VM, resizes, and starts it. Type `yes`.

**What just happened?** Terraform created a network, a firewall hole just for IAP, a low-power identity, and a VM that uses all three. You reached the VM without it ever having a public address. The resize worked in place because `allow_stopping_for_update = true`.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`.

✅ `Destroy complete! Resources: 6 destroyed.` Check nothing is left:

```bash
gcloud compute instances list --filter="name=tf-learning-vm"
```

(Empty result means it is gone.)

## ⚠️ Common mistakes

- **Forgetting `allow_stopping_for_update`.** Resize plans fail with a message about stopping the instance.
- **Wrong zone for the region.** The zone must start with the region name (`us-central1-a` is in `us-central1`).
- **Missing network tag.** The firewall rule targets `ssh-iap`, so without the tag IAP SSH fails with a timeout.
- **Using the default service account.** It is usually over-powered.
- **Expecting the internet from a no-public-IP VM.** You would need Cloud NAT (you will see it in module 23).
- **Leaving the VM running.** It keeps costing money.
- **Changing the startup script and being surprised.** It can restart or replace the VM. Always read the plan.

## ✅ Check yourself

1. How do you make a VM with no public IP?
2. Why create a dedicated service account?
3. What does `allow_stopping_for_update = true` do?
4. How do you SSH into a VM with no public IP?
5. What happens to a VM's disk and VM cost if you only stop it?

<details>
<summary>Answers</summary>

1. Leave out the `access_config` block inside `network_interface`.
2. So the VM has only the rights you give it, not the broad default account.
3. It lets Terraform stop the VM to apply changes that need a stop, then start it again.
4. Use IAP: `gcloud compute ssh NAME --zone ZONE --tunnel-through-iap`, with a firewall rule that allows `35.235.240.0/20` on port 22.
5. You stop paying for CPU and memory, but you still pay for the disk.

</details>

## 📚 Official docs

- [google_compute_instance](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance)
- [google_service_account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/google_service_account)
- [Resource lifecycle and behavior](https://developer.hashicorp.com/terraform/language/resources/behavior)
- [String templates and heredocs](https://developer.hashicorp.com/terraform/language/expressions/strings)
- [Google provider reference](https://registry.terraform.io/providers/hashicorp/google/latest/docs)

**Next:** [22 – GCP: Storage bucket and IAM](../22-gcp-storage-bucket-and-iam/Readme.md)
