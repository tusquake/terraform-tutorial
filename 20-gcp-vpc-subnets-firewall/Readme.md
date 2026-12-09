# GCP: VPC, Subnets and Firewall  🏗️

Every cloud server lives on a network. In this module you build your own private network in GCP and decide what traffic may enter.

## 🧠 The big idea (real-world analogy)

Think of **an office campus with fenced buildings**.

- The **campus** is your private network (VPC). It is yours alone.
- Inside the campus are **buildings** (subnets). Each has its own range of room numbers (IP addresses).
- **Security guards** at doors (firewall rules) decide who may come in. Default rule: nobody enters.
- A **guest pass** limited to one gate (a tag) lets you open a door only for certain rooms.

| Real world | Terraform / GCP |
|---|---|
| The campus | `google_compute_network` (VPC) |
| A building | `google_compute_subnetwork` |
| Room numbers | IP range (CIDR), like `10.10.0.0/24` |
| Guard rules | `google_compute_firewall` |
| A label on a room for the guard to read | **Network tag** |

> ⚠️ **Where the analogy breaks:** a real campus is in one place. A GCP VPC is **global**: one network spans all regions, and only the **subnets** are tied to a region.

## 🤔 Why do we need this?

Without your own network design:

- Servers land on the shared `default` network that opens many ports to everyone.
- You cannot separate the web tier from the database.
- Mistakes are hard to find, because nothing is written down in code.

With Terraform, the network is described in a file. You can review it, copy it, and rebuild it exactly.

## ⚡ In one minute

- A **VPC** is a private, global network in your project.
- A **subnet** is a regional slice of a VPC with an IP range.
- A **CIDR** like `10.10.0.0/24` means "256 addresses starting at 10.10.0.0".
- **Custom mode** (`auto_create_subnetworks = false`) means you choose the subnets.
- A **firewall rule** allows traffic in (ingress) or out (egress). Incoming traffic is blocked unless a rule allows it.
- **Tags** let one rule target only some machines.

## 🧱 What you will build

```
VPC: tf-learning-vpc  (custom mode)
 ├── subnet tf-learning-app  10.10.0.0/24   (us-central1)
 ├── subnet tf-learning-db   10.10.1.0/24   (us-central1, private Google access)
 └── firewall rules
      ├── allow-internal   10.10.0.0/16 → tcp, udp, icmp
      ├── allow-iap-ssh    35.235.240.0/20 → tcp:22, tag "ssh-iap"
      └── allow-web        0.0.0.0/0 → tcp:80,443, tag "web"
```

You create **no servers** here, so there is nothing to pay for.

## 📖 Words you'll see

- **VPC**: Virtual Private Cloud, your private network.
- **Subnet**: a range of IPs in one region.
- **CIDR**: a short way to write an IP range. `/24` = 256 addresses, `/16` = 65,536.
- **Ingress / egress**: traffic coming in / going out.
- **Network tag**: a plain label put on a VM that firewall rules can target.
- **IAP**: Identity-Aware Proxy. A Google service that lets you SSH in without a public IP. Its source range is `35.235.240.0/20`.
- **Private Google access**: lets machines with no public IP still reach Google APIs.

## 🛠️ Before you start

- Finish module 19 (login with ADC, `project_id` ready).
- **Cost: free.** VPCs, subnets and firewall rules do not cost anything by themselves. Servers and NAT do. We add none here.

## 🔧 Concept 1: a custom-mode VPC

```hcl
resource "google_compute_network" "main" {
  name                    = "tf-learning-vpc"
  auto_create_subnetworks = false

  depends_on = [google_project_service.compute]
}
```

- `name` is the network name in GCP.
- `auto_create_subnetworks = false` means: do not auto-create a subnet in every region. We make our own.
- `depends_on` waits until the Compute API is enabled (this module enables it in the same file).

## 🔧 Concept 2: subnets

```hcl
resource "google_compute_subnetwork" "app" {
  name          = "tf-learning-app"
  region        = var.region
  network       = google_compute_network.main.id
  ip_cidr_range = "10.10.0.0/24"
}
```

- `network = google_compute_network.main.id` links the subnet to the VPC. It also tells Terraform to create the VPC **first**.
- `ip_cidr_range` is the block of IPs. Ranges in one VPC must not overlap.
- The second subnet adds `private_ip_google_access = true`, so no-public-IP machines in it can still call Google APIs.

Pick ranges from private blocks: `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`.

## 🔧 Concept 3: firewall rules

```hcl
resource "google_compute_firewall" "allow_internal" {
  name      = "tf-learning-allow-internal"
  network   = google_compute_network.main.name
  direction = "INGRESS"
  priority  = 1000

  source_ranges = ["10.10.0.0/16"]

  allow { protocol = "tcp" }
  allow { protocol = "udp" }
  allow { protocol = "icmp" }
}
```

- `direction = "INGRESS"` is traffic **coming in**.
- `priority` is a number from 0 to 65535. A **lower number wins**. 1000 is the default.
- `source_ranges` is who may send. Here: our own `10.10.0.0/16` space.
- Each `allow` block opens one protocol. With no `ports`, all ports are open for that protocol.
- Without an allow rule, **ingress is denied by default**. Egress is allowed by default.

## 🔧 Concept 4: tags and a safer SSH rule

```hcl
resource "google_compute_firewall" "allow_iap_ssh" {
  name          = "tf-learning-allow-iap-ssh"
  network       = google_compute_network.main.name
  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["ssh-iap"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}
```

- `target_tags` limits this rule to VMs that carry the tag `ssh-iap`.
- `35.235.240.0/20` is Google's IAP range. So only IAP can reach SSH, not the whole internet.
- Port 22 is SSH. Never open it to `0.0.0.0/0` on real systems.

The web rule is the same idea, but open to the world on ports 80 and 443, and only for VMs tagged `web`.

## 🔧 Concept 5: outputs with a map

```hcl
output "subnet_cidrs" {
  value = {
    (google_compute_subnetwork.app.name) = google_compute_subnetwork.app.ip_cidr_range
    (google_compute_subnetwork.db.name)  = google_compute_subnetwork.db.ip_cidr_range
  }
}
```

Parentheses around a key tell Terraform "use the value of this expression as the key name".

## 🧪 Hands-on

Work inside `20-gcp-vpc-subnets-firewall`.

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

✅ `Plan: 7 to add, 0 to change, 0 to destroy.` (API, VPC, 2 subnets, 3 firewall rules).

**Step 3. Apply.**

```bash
terraform apply
```

Type `yes`.

✅ `Apply complete! Resources: 7 added.` and outputs for network, subnet CIDRs and firewall rule names.

**Step 4. Look at it with gcloud.**

```bash
gcloud compute networks list --filter="name=tf-learning-vpc"
gcloud compute networks subnets list --filter="network:tf-learning-vpc"
gcloud compute firewall-rules list --filter="network:tf-learning-vpc"
```

✅ One network, two subnets and three rules, matching your code.

**Step 5. Change something and watch the plan.**

Edit the web rule and change ports to `["80"]`, then:

```bash
terraform plan
```

✅ The plan shows an **update in place** (`~`) to `allow_web`, not a replacement.

Undo the edit before the next step (or apply it, either is fine).

**What just happened?** Terraform worked out the order from the references. The VPC came first, then subnets and firewall rules, which point at it. Nothing runs on this network yet. It is an empty, protected campus ready for servers (next module).

## 🧹 Clean up

```bash
terraform destroy
```

✅ `Destroy complete! Resources: 7 destroyed.` The Compute API stays on (`disable_on_destroy = false`).

## ⚠️ Common mistakes

- **Overlapping subnet ranges.** Terraform or GCP will refuse. Plan your CIDRs on paper first.
- **Opening SSH to `0.0.0.0/0`.** Use IAP or a narrow range.
- **Using the `default` network for real work.** It has broad open rules.
- **Forgetting tags.** A rule with `target_tags` does nothing until a VM carries the tag.
- **Using a priority that hides another rule.** Lower numbers are checked first.
- **Referencing by name string instead of the resource.** A plain string hides the dependency, so ordering can break. Use `resource.attribute`.
- **Removing a subnet still used by a VM.** GCP blocks it.

## ✅ Check yourself

1. Is a GCP VPC regional or global? What about a subnet?
2. What does `10.10.0.0/24` mean?
3. Is incoming traffic allowed or denied by default?
4. What do `target_tags` do?
5. Why use IAP for SSH instead of opening port 22 to everyone?
6. In a firewall rule, does priority 100 or 1000 win?

<details>
<summary>Answers</summary>

1. The VPC is global. A subnet is regional.
2. 256 IP addresses, from 10.10.0.0 to 10.10.0.255.
3. Denied. You must add an allow rule.
4. They limit the rule to VMs that carry matching tags.
5. IAP only lets authenticated users in over a narrow Google range. Port 22 open to everyone invites attacks.
6. 100. A lower number means a higher priority.

</details>

## 📚 Official docs

- [google_compute_network](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network)
- [google_compute_subnetwork](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork)
- [google_compute_firewall](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall)
- [Resource references and dependencies](https://developer.hashicorp.com/terraform/language/resources/behavior#resource-dependencies)
- [Google provider reference](https://registry.terraform.io/providers/hashicorp/google/latest/docs)

**Next:** [21 – GCP: Compute instance](../21-gcp-compute-instance/Readme.md)
