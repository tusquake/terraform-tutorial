# 12 - GCP Networking at Scale  🏗️

> Plan IP space once, share one network with many teams, control traffic with firewall policies, and avoid the changes that delete a network.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~75 min | **Cost:** small. The VPC, subnets, firewall and DNS zone are free; Cloud NAT and the Private Service Connect endpoint bill by the hour (cents). Destroy at the end.

---

## 🧠 The big idea (real-world analogy)

Think of a **city road network**.

You do not let every company build its own roads wherever it likes. A city planner **reserves the land first** (IP plan), builds a few **main roads** that many companies share (Shared VPC), puts **checkpoints** at the city gates (firewall policies), builds **one-way exits** to the outside world (Cloud NAT), and runs **private tunnels** to the utility company (Private Service Connect).

| City | GCP |
|---|---|
| Land survey and zoning | **IP plan** with `cidrsubnet` |
| The main road system | **VPC network** |
| A neighbourhood | **Subnet** |
| Shared roads, companies own their buildings | **Shared VPC** (host project + service projects) |
| City-wide checkpoint rules | **Hierarchical firewall policies** |
| Exit ramp with one shared address | **Cloud NAT** (behind a Cloud Router) |
| Private tunnel to the power company | **Private Service Connect** |
| Phone book for the city | **Cloud DNS** |
| Two cities with a bridge | **VPC peering** |

**Where it breaks:** real roads can be widened later. A subnet's IP range can only **grow**, never shrink or move, and an overlapping range can never be peered. Mistakes in the plan are expensive.

---

## 🤔 Why does this matter at scale?

- Two teams both picked `10.0.0.0/16`. Months later the companies must connect and they **cannot peer** because the ranges overlap. The fix is to rebuild one network.
- A subnet is renamed in code. Terraform plans **destroy and create** the subnet. It still has VMs attached, so the apply fails halfway.
- Every team has its own VPC and its own firewall rules. A security review has to read 60 different rule sets.
- A VM in a private subnet needs to `apt install`. Somebody gives it a public IP "just for now". It stays for two years.
- Someone opens `0.0.0.0/0` on port 22 in a console "for five minutes".

---

## ⚡ In one minute

1. **Plan IPs first.** One supernet, carve subnets with `cidrsubnet()`, keep the numbers in a variable.
2. **Never overlap** ranges that may ever connect (other clouds, on-prem, peered VPCs).
3. **Shared VPC**: one host project owns the network. Service projects get access **per subnet**.
4. **Firewall policies** (network, folder, org level) replace piles of per-VPC rules. Lower priority number wins.
5. **Cloud NAT** gives private VMs outbound access without public IPs.
6. **Private Service Connect** reaches Google APIs and published services over private IPs.
7. **Peering is not transitive.** Hub-and-spoke through peering needs care.
8. Many network changes are **delete and recreate**. Learn which, and read every plan.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **VPC network** | A global private network in GCP. Subnets are regional. |
| **Custom mode VPC** | You create each subnet yourself (`auto_create_subnetworks = false`). The right choice. |
| **CIDR** | Notation for an IP range, such as `10.20.0.0/24` (256 addresses). |
| **Supernet** | The large block you slice smaller subnets from. |
| **Secondary range** | An extra range on a subnet, used for GKE pods and services. |
| **Shared VPC** | A host project shares its subnets with service projects. |
| **Cloud Router** | A managed router. Needed by NAT, VPN and interconnect. |
| **Cloud NAT** | Outbound-only address translation for VMs without public IPs. |
| **Network firewall policy** | A named set of rules attached to a VPC (or folder/org). |
| **Hierarchical firewall policy** | A policy attached to an org or folder, inherited by every VPC below. |
| **PSC** | Private Service Connect. A private endpoint inside your VPC for Google APIs or another team's service. |
| **Peering** | A direct, non-transitive link between two VPCs. |

---

## 🛠️ Before you start

**Assumed you can already:** create a VPC, subnets and firewall rules with Terraform, read CIDR notation, use `for_each` and `dynamic` blocks (module 06), and use `cidrsubnet` at a basic level.

**You need:** a **sandbox** GCP project with billing, `gcloud auth application-default login` and Terraform 1.9+. Cost note: Cloud NAT and the PSC endpoint cost a few cents per hour. **Destroy at the end.** Region `us-central1`; project is always the variable `project_id`.

**Free option:** you can do the IP planning exercise with `terraform console` and no credentials, and `validate`.

**Files:** `variables.tf` (the IP plan), `main.tf` (everything), `outputs.tf`, `versions.tf`.

---

## 1. IP planning: the part you cannot undo

### 1.1 Rules

1. Use private ranges from **RFC 1918**: `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`.
2. Give each network (environment, region, cloud, office) its own **non-overlapping** block.
3. Keep a **register**: a table or file of who owns which block. Code is the register if it is in one repo.
4. Leave **room to grow**. A subnet range can be expanded later, but not shrunk, and only by making the prefix shorter.
5. GCP reserves 4 addresses per subnet (first two and last two), so a `/29` gives you 4 usable, not 8.

### 1.2 `cidrsubnet()` made simple

```hcl
cidrsubnet("10.20.0.0/16", 8, 0)   # "10.20.0.0/24"
cidrsubnet("10.20.0.0/16", 8, 1)   # "10.20.1.0/24"
cidrsubnet("10.20.0.0/16", 6, 1)   # "10.20.4.0/22"
```

The three arguments:

- the **supernet**,
- **newbits**: how many bits to add to the prefix (16 + 8 = a `/24`),
- **netnum**: which block of that size (counting from 0).

Think of it as cutting a cake: `newbits` says how thin the slices are, `netnum` says which slice.

### 1.3 Keep the numbers in data

```hcl
variable "subnets" {
  type = map(object({
    newbits = number
    netnum  = number
  }))
  default = {
    app = { newbits = 8, netnum = 0 }
    db  = { newbits = 8, netnum = 1 }
    gke = { newbits = 6, netnum = 1 }
  }
}

locals {
  subnet_cidrs = {
    for name, s in var.subnets : name => cidrsubnet(var.supernet, s.newbits, s.netnum)
  }
}
```

Why not compute `netnum` from a position (like `index()`)? Because **adding a subnet in the middle would shift the others**, and every shifted subnet changes its CIDR, which forces replacement. Explicit numbers in a map never move.

Try it free, now:

```bash
terraform init -backend=false
echo 'local.subnet_cidrs' | terraform console -var project_id=anything
```

Then edit a number so two ranges overlap and see that Terraform **does not stop you**: `cidrsubnet` only slices; it does not check for overlap. Production code adds a guard, for example a `check` block or a variable validation comparing ranges, or a policy test (module 17).

### 1.4 Secondary ranges for GKE

GKE gives pods and services their own ranges on a subnet. Pick them from a separate block (here `10.64.0.0/16` and `10.65.0.0/20`) so they never collide with VM addresses, and size pods generously: a `/24` per node is the default for pods, so a 100-node cluster needs about a `/17` of pod space. Module 15 returns to this.

---

## 2. The VPC and subnets in code

```hcl
resource "google_compute_network" "main" {
  name                    = "${var.name_prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "GLOBAL"
}

resource "google_compute_subnetwork" "this" {
  for_each = local.subnet_cidrs

  name                     = "${var.name_prefix}-${each.key}"
  region                   = var.region
  network                  = google_compute_network.main.id
  ip_cidr_range            = each.value
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}
```

- `auto_create_subnetworks = false` is **custom mode**. Auto mode creates a subnet in every region with fixed ranges that **will** overlap with your other networks.
- `private_ip_google_access` lets VMs without public IPs reach Google APIs.
- `log_config` turns on **VPC Flow Logs**. They cost money in proportion to traffic. Sample at 0.5 or lower in busy networks.
- Use `for_each` keyed by a stable name. A list index would make each subnet depend on its position.

### 2.1 The delete-and-recreate traps

| Change | What happens |
|---|---|
| Rename a **network** | Replace. All attached resources fail to detach |
| Rename a **subnet** (`name`) | Replace. Fails if VMs or clusters are using it |
| Change `ip_cidr_range` to a **larger** block (shorter prefix) that contains the old one | In-place expand (allowed) |
| Change `ip_cidr_range` to anything else | Replace |
| Change `region` | Replace |
| Change `auto_create_subnetworks` | Replace |
| Change a **secondary range** that is in use | Fails or replaces; avoid |
| Change `routing_mode` | In-place |
| Change a firewall rule | In-place (rules are cheap) |

Protect yourself:

```hcl
lifecycle {
  prevent_destroy = true   # on network and subnets in production
}
```

And rely on plan review: any `-/+` on a network or subnet resource is a stop sign. If you must rename in code but not in the cloud, use a `moved` block or keep `name` fixed (module 20).

---

## 3. Firewall: policies instead of piles of rules

### 3.1 Three layers

| Layer | Resource | Scope | Used for |
|---|---|---|---|
| **Hierarchical policy** | `google_compute_firewall_policy` (+ rule, + association to org or folder) | Everything below that folder | Company-wide must-haves ("block RDP from internet", "allow IAP") |
| **Network firewall policy** | `google_compute_network_firewall_policy` | One VPC | The baseline for a network |
| **Legacy VPC firewall rules** | `google_compute_firewall` | One VPC | Still works. Fine for simple cases |

**Evaluation order** (simplified): organization policy → folder policy → VPC firewall rules / network policy → implied rules. A rule can `allow`, `deny`, or `goto_next` (hand the decision to the next layer). That `goto_next` action is how a central team sets guard rails while letting teams add their own allows below.

Lower **priority number = evaluated first**. Keep gaps (1000, 1100, 1200) so you can insert later.

### 3.2 In code

```hcl
resource "google_compute_network_firewall_policy" "main" {
  name = "${var.name_prefix}-policy"
}

resource "google_compute_network_firewall_policy_rule" "allow_iap_ssh" {
  firewall_policy = google_compute_network_firewall_policy.main.name
  rule_name       = "allow-iap-ssh"
  priority        = 1100
  direction       = "INGRESS"
  action          = "allow"
  enable_logging  = true

  match {
    src_ip_ranges = ["35.235.240.0/20"]   # Google's IAP range

    layer4_configs {
      ip_protocol = "tcp"
      ports       = ["22"]
    }
  }
}

resource "google_compute_network_firewall_policy_association" "main" {
  name              = "${var.name_prefix}-assoc"
  attachment_target = google_compute_network.main.id
  firewall_policy   = google_compute_network_firewall_policy.main.name
}
```

Key points:

- A **policy** by itself does nothing. The **association** attaches it to a VPC.
- IAP (Identity-Aware Proxy) TCP forwarding lets people SSH without public IPs or VPN. The source range is Google's, not the internet.
- `enable_logging` records matches in Cloud Logging. Log your **denies** and sensitive allows, not every packet.
- Rules can target by **secure tags** (IAM-governed tags) instead of network tags, which are plain strings anyone with VM edit rights can set. At scale, prefer secure tags (check the docs for the current arguments on `target_secure_tags`).

### 3.3 Hierarchical policies (read-only here)

```hcl
# Needs organization permissions, so it is not in this folder's code.
resource "google_compute_firewall_policy" "org" {
  parent      = "organizations/${var.org_id}"
  short_name  = "org-baseline"
  description = "Company-wide guard rails"
}

resource "google_compute_firewall_policy_association" "org" {
  name              = "org-baseline"
  attachment_target = "organizations/${var.org_id}"
  firewall_policy   = google_compute_firewall_policy.org.name
}
```

Rules are added with `google_compute_firewall_policy_rule`. Check the registry docs for the exact current arguments before using them. These belong in the landing zone stack (module 11) because they are owned by the platform team.

---

## 4. Shared VPC

```mermaid
graph TD
  H[Host project: owns VPC and subnets] --> S1[Service project A]
  H --> S2[Service project B]
  S1 --> VM1[VMs and GKE use host subnets]
  S2 --> VM2[VMs and GKE use host subnets]
```

```hcl
resource "google_compute_shared_vpc_host_project" "host" {
  project = var.project_id
}

resource "google_compute_shared_vpc_service_project" "service" {
  for_each        = toset(var.service_project_ids)
  host_project    = google_compute_shared_vpc_host_project.host.project
  service_project = each.value
}

resource "google_compute_subnetwork_iam_member" "app_users" {
  project    = var.project_id
  region     = var.region
  subnetwork = google_compute_subnetwork.this["app"].name
  role       = "roles/compute.networkUser"
  member     = "group:app-team@example.com"
}
```

(In the folder code these are switched off with `enable_shared_vpc_host = false`, because enabling a host project needs organization-level permission.)

Why this pattern wins at scale:

| Benefit | Detail |
|---|---|
| **One network team** | Network and firewall changes happen in one place |
| **Teams keep their own projects** | Billing, quota and IAM stay with the team |
| **Least privilege per subnet** | `roles/compute.networkUser` granted on a **subnet**, not the whole project |
| **No peering mesh** | All workloads share one routing domain |

Things to watch:

- A host project **cannot be undone cleanly** while service projects are attached.
- Granting `networkUser` at project level exposes **every** subnet. Grant per subnet.
- GKE in a service project needs extra roles for its service agents on the host project (Host Service Agent User and Network User). Module 15 covers this.
- Quotas count in the **host** project for network resources and in service projects for VMs.

---

## 5. Getting out and getting to Google privately

### 5.1 Cloud Router and Cloud NAT

```hcl
resource "google_compute_router" "main" {
  name    = "${var.name_prefix}-router"
  region  = var.region
  network = google_compute_network.main.id
}

resource "google_compute_router_nat" "main" {
  name                               = "${var.name_prefix}-nat"
  router                             = google_compute_router.main.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}
```

- NAT is **regional**. You need one per region where private VMs need internet.
- `AUTO_ONLY` lets Google pick the external IPs. For partners who **allow-list your IPs**, use `MANUAL_ONLY` with reserved `google_compute_address` resources.
- With many VMs hitting the same destination, you can **run out of NAT ports** (error shows as dropped connections and `OUT_OF_RESOURCES` in NAT logs). Raise `min_ports_per_vm` or add IPs.

### 5.2 Private Service Connect for Google APIs

```hcl
resource "google_compute_global_address" "psc_apis" {
  name         = "${var.name_prefix}-psc-apis"
  purpose      = "PRIVATE_SERVICE_CONNECT"
  address_type = "INTERNAL"
  network      = google_compute_network.main.id
  address      = "10.30.0.5"
}

resource "google_compute_global_forwarding_rule" "psc_apis" {
  name                  = "pscgoogleapis"
  network               = google_compute_network.main.id
  ip_address            = google_compute_global_address.psc_apis.id
  target                = "all-apis"
  load_balancing_scheme = ""
}
```

This creates an **internal IP in your own address space** that fronts Google APIs. Benefits: traffic never leaves Google's network, you can reach APIs from on-prem over VPN/Interconnect to that IP, and you control the address. Rules of thumb:

- The address must be **outside every subnet range** in the VPC (that is why we used `10.30.0.5`, not inside `10.20.0.0/16`).
- The forwarding-rule name has strict limits (letters and digits, short). If creation fails on the name, shorten it.
- `target = "all-apis"` reaches all Google APIs. `"vpc-sc"` targets the VPC Service Controls set. Check the docs for which you need.
- You still need **DNS** so that `*.googleapis.com` resolves to this IP. Look up the current Google guidance for the DNS records or `p.googleapis.com` naming before relying on it.

PSC also lets you **publish your own service** (producer side) and consume other teams' services through a private endpoint, with no peering and no overlap problem, because address spaces stay separate.

### 5.3 Private DNS

```hcl
resource "google_dns_managed_zone" "internal" {
  name       = "${var.name_prefix}-internal"
  dns_name   = "corp.internal."
  visibility = "private"

  private_visibility_config {
    networks {
      network_url = google_compute_network.main.id
    }
  }
}
```

The `dns_name` must end with a dot. A private zone resolves only inside the listed networks. At scale, a common design is a **central DNS project** with **DNS peering** or forwarding zones so every spoke resolves the same names.

---

## 6. Hub and spoke, and the peering limits

```hcl
resource "google_compute_network_peering" "hub_to_spoke" {
  name         = "hub-to-spoke"
  network      = google_compute_network.main.self_link
  peer_network = google_compute_network.spoke.self_link
}

resource "google_compute_network_peering" "spoke_to_hub" {
  name         = "spoke-to-hub"
  network      = google_compute_network.spoke.self_link
  peer_network = google_compute_network.main.self_link
}
```

A peering is **two halves**. Both must exist, or the link stays `INACTIVE`.

Limits that shape the design:

| Limit | Consequence |
|---|---|
| **Not transitive** | Spoke A cannot reach spoke B through the hub, nor reach on-prem through the hub's VPN without extra setup (custom route exchange) |
| **No overlapping ranges** | Plan IPs (section 1) |
| **Max peerings per network** (check the current quota) | A big hub-and-spoke hits a ceiling |
| **Routes not exported by default** | `export_custom_routes` / `import_custom_routes` must be set on both sides if you want to share VPN routes |

Alternatives at scale: **Shared VPC** (one network, many projects), **Network Connectivity Center** (a hub that connects spokes, including on-prem and other clouds, with transitive routing), or **HA VPN** between VPCs. Pick by size: Shared VPC for most internal workloads, NCC for many sites, peering for a few small links.

---

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| Shared VPC | One network, central control, per-subnet IAM | Needs org setup, host project is critical | Most multi-team orgs |
| Many VPCs + peering | Strong isolation | Not transitive, quotas, overlap risk | A few isolated networks |
| NCC hub | Transitive, hybrid-friendly | Extra cost and concept | Many sites, hybrid, multi-cloud |
| Hierarchical firewall policy | Central guard rails | Mistakes affect everyone | Always for baseline denies |
| Per-VPC rules only | Simple | Drift between VPCs | Small setups |
| Cloud NAT | No public IPs, simple | Port exhaustion, per-region | Private workloads needing outbound |
| PSC for Google APIs | Private, on-prem friendly | IP + DNS setup | Locked-down or hybrid environments |
| Private Google Access only | Free, easy | Uses Google public ranges | Simple cases |

### Failure modes and blast radius

- **Overlap discovered late**: cannot peer or connect. The fix is renumbering, which is a project.
- **Destructive change on a subnet in use**: apply fails mid-way, leaving partial state. Prevent with `prevent_destroy` and plan review.
- **Firewall mistake at org level**: affects every VPC at once. Make changes via PR with senior review; test in a non-prod folder first.
- **NAT port exhaustion**: intermittent outbound failures that look like network flakiness.
- **Host project deleted or damaged**: every service project loses networking. Treat as tier-0; protect with `prevent_destroy`, org policy and strong IAM.
- **DNS misconfiguration**: "network is up but nothing resolves". Test DNS, not just ping.

### Limits to remember (check current quotas)

- Subnet ranges can only be expanded, never shrunk.
- 4 reserved addresses per subnet.
- Quotas on firewall rules, peerings, subnets per project, NAT ports and IPs.
- Firewall policy rule counts and attributes per policy.
- Routes and peering do not provide transitivity.

### Security

- Default deny ingress, then allow narrowly. Prefer IAP over public SSH.
- No public IPs on VMs by default (org policy `compute.vmExternalIpAccess`).
- Use secure tags rather than free-text network tags.
- Turn on flow logs and firewall logging where it counts; ship to central logs (module 11).
- VPC Service Controls add a perimeter around Google APIs against data exfiltration. They are powerful and tricky, so introduce them in dry-run mode.

### Cost

| Item | Cost shape |
|---|---|
| VPC, subnets, firewall policy, private DNS zone | Free or nearly |
| Cloud NAT | Per gateway-hour plus data processed |
| PSC endpoint | Per hour plus data |
| Flow logs | Logging ingestion, scales with traffic |
| Cross-region and egress traffic | Often the largest hidden line |
| Static external IPs not in use | Charged while idle |

### Anti-patterns

- Auto-mode VPCs.
- `0.0.0.0/0` allow rules "temporarily".
- One giant `/8` for everything with no register.
- Subnets in a list keyed by index.
- Per-team firewall rules with no baseline.
- Treating peering as a transit network.

### What big teams do

A **network platform team** owns the host project, IP register and firewall baseline. Teams request subnets through a PR to a map like `var.subnets`. IP allocation is automated (an IPAM tool or a repo-checked CSV) with a test that fails on overlap. Org-level policies deny dangerous defaults; network changes get their own pipeline and approvers; and the network layer's outputs are the contract for GKE, MIG and app stacks (module 22).

---

## 🧪 Hands-on

### Part A: free and local

```bash
cd 12-gcp-networking-at-scale
terraform init
terraform validate
echo 'local.subnet_cidrs' | terraform console -var project_id=anything
```

✅ You see `app = 10.20.0.0/24`, `db = 10.20.1.0/24`, `gke = 10.20.4.0/22`.

Now explore the maths:

```bash
echo 'cidrsubnet("10.20.0.0/16", 8, 5)' | terraform console
echo 'cidrhost("10.20.4.0/22", 1)' | terraform console
echo 'cidrnetmask("10.20.4.0/22")' | terraform console
```

✅ `10.20.5.0/24`, `10.20.4.1`, `255.255.252.0`.

### Part B: real GCP (sandbox, a few cents)

```bash
gcloud auth application-default login
terraform plan  -var project_id=YOUR_SANDBOX_PROJECT
terraform apply -var project_id=YOUR_SANDBOX_PROJECT
```

✅ About 18 resources: VPC, 3 subnets, router, NAT, a firewall policy with rules, a PSC address and endpoint, a private DNS zone, a second VPC and two peering halves. Outputs list subnet CIDRs and ids.

**What just happened?** Subnets came from one supernet plan, the firewall policy was attached by an association, and peering was created as two halves.

Check the result in the console or CLI:

```bash
gcloud compute networks subnets list --project YOUR_SANDBOX_PROJECT
gcloud compute networks peerings list --project YOUR_SANDBOX_PROJECT
```

✅ Peering state is `ACTIVE` on both sides.

### Part C: see a destroy-and-recreate trap (read the plan, do not apply)

Change the `db` entry in `var.subnets` default to `netnum = 9`, then:

```bash
terraform plan -var project_id=YOUR_SANDBOX_PROJECT
```

✅ The plan shows `google_compute_subnetwork.this["db"] must be replaced` because `ip_cidr_range` changed to an unrelated block. Cancel and revert the edit. That `-/+` on a subnet is the stop sign from section 2.1.

---

## 🧹 Clean up

```bash
terraform destroy -var project_id=YOUR_SANDBOX_PROJECT
rm -rf .terraform .terraform.lock.hcl terraform.tfstate*
```

If the destroy fails on the subnet because something is still attached, remove the attached resource first. NAT and the PSC endpoint are the parts that keep billing, so confirm they are gone:

```bash
gcloud compute routers list --project YOUR_SANDBOX_PROJECT
gcloud compute forwarding-rules list --global --project YOUR_SANDBOX_PROJECT
```

---

## ⚠️ Common mistakes

| Mistake | Fix |
|---|---|
| Auto-mode VPC | `auto_create_subnetworks = false` |
| Overlapping ranges across environments | Central IP register and an automated test |
| Renaming a subnet or network in code | Keep names stable; use `moved` or accept a planned rebuild |
| Computing `netnum` from list position | Store explicit numbers in a map |
| Only one half of a peering | Create both sides |
| `networkUser` at project level | Grant per subnet |
| PSC address inside a subnet range | Use an address outside all subnets |
| Forgetting DNS for PSC | Add the right zone and records |
| Public IPs to solve outbound access | Cloud NAT |
| Peering used as transit | Use Shared VPC, NCC or VPN |

---

## ✅ Check yourself

**1. What does `cidrsubnet("10.20.0.0/16", 8, 3)` return and why?**
<details><summary>Answer</summary>
`10.20.3.0/24`. Prefix 16 plus 8 new bits gives a /24, and block number 3 (counting from 0) starts at third octet 3.
</details>

**2. Why use a map with explicit `netnum` instead of a list?**
<details><summary>Answer</summary>
With a list, inserting an item shifts the rest, changing their CIDRs and forcing replacement. Explicit numbers never move.
</details>

**3. Is VPC peering transitive?**
<details><summary>Answer</summary>
No. A reaches B and B reaches C does not mean A reaches C. Use Shared VPC, NCC or VPN for transit.
</details>

**4. Why does a firewall policy need an association?**
<details><summary>Answer</summary>
The policy is a reusable object. The association attaches it to a VPC, folder or organization. Without it, no rule applies.
</details>

**5. (Architect) You are asked to design networking for 30 teams across prod and non-prod. What do you propose?**
<details><summary>Answer</summary>
Two Shared VPC host projects (prod, nonprod), one supernet plan with a register and automated overlap test, per-subnet networkUser grants, hierarchical firewall policy for baseline denies, Cloud NAT per region, PSC for Google APIs, central DNS, and a network platform team that owns the stack through PRs. Layer the stacks: foundation, network, app.
</details>

**6. (Architect) A subnet rename plan shows `-/+`. How do you prevent it from ever reaching production?**
<details><summary>Answer</summary>
`prevent_destroy` on networks and subnets, stable names and map keys, a CI policy that blocks `delete` actions on network resource types without an exception label, and plan review by the network owners.
</details>

---

## 🎤 Interview questions

<details><summary>1. Why custom-mode VPCs?</summary>
Auto mode creates fixed ranges in every region that overlap with other networks. Custom mode lets you plan IPs.
</details>

<details><summary>2. Shared VPC vs VPC peering?</summary>
Shared VPC: one network shared by many projects, central control, per-subnet IAM. Peering: two separate networks linked, non-transitive, ranges must not overlap.
</details>

<details><summary>3. How do VMs without external IPs reach the internet?</summary>
Cloud NAT on a Cloud Router. For Google APIs, Private Google Access or Private Service Connect.
</details>

<details><summary>4. How do firewall policy levels interact?</summary>
Organization, then folder, then network. Rules evaluate by priority, and `goto_next` passes the decision down to the next level.
</details>

<details><summary>5. What changes to a subnet force replacement?</summary>
Name, region, network, or any CIDR change that is not an expansion containing the old range.
</details>

<details><summary>6. What is Private Service Connect?</summary>
A private endpoint (an internal IP in your VPC) for Google APIs or for services published by other teams or vendors, without peering or address overlap concerns.
</details>

---

## 📚 Official docs

- [VPC overview](https://cloud.google.com/vpc/docs/vpc)
- [Shared VPC](https://cloud.google.com/vpc/docs/shared-vpc)
- [Firewall policies](https://cloud.google.com/firewall/docs/firewall-policies-overview)
- [Cloud NAT](https://cloud.google.com/nat/docs/overview)
- [Private Service Connect](https://cloud.google.com/vpc/docs/private-service-connect)
- [VPC Network Peering](https://cloud.google.com/vpc/docs/vpc-peering)
- [cidrsubnet function](https://developer.hashicorp.com/terraform/language/functions/cidrsubnet)
- [google_compute_network_firewall_policy_rule](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_firewall_policy_rule)

---

**Previous:** [11 - GCP landing zone with Terraform](../11-gcp-landing-zone-with-terraform/Readme.md)  |  **Next:** [13 - GCP compute patterns: MIG and rollouts](../13-gcp-compute-patterns-mig-and-rollouts/Readme.md)
