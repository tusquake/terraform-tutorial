# GKE in Production with Terraform  🏗️

> Build a Google Kubernetes Engine cluster that is private, upgradable and hard to destroy by accident, and keep the cluster and the apps on it in separate Terraform stacks.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~75 min | **Cost:** small (one zonal cluster with one small node and Cloud NAT; destroy at the end)

## 🧠 The big idea (real-world analogy)

Think of **a shopping mall**.

- The **mall building** (the cluster) is owned by the landlord. It has a **management office** (the control plane) that you rent, and **floors with shops** (node pools).
- **Security** at the door lets in only people from approved lists (private nodes, authorized networks).
- Each shop has its **own key to its own stockroom**, not a master key (Workload Identity).
- The landlord does **renovations on a schedule**, floor by floor, so shops stay open (release channels, maintenance windows, surge upgrades).
- **Shops** (apps) are managed by the shop owners. The landlord does not repaint a shop's walls when painting the lobby. They are separate contracts (separate Terraform stacks).

| Real world | Terraform / GKE |
|---|---|
| Mall building | The cluster (`google_container_cluster`) |
| Management office | Control plane (managed by Google) |
| Floors | Node pools (`google_container_node_pool`) |
| Door security | Private nodes, authorized networks |
| Key to one stockroom | Workload Identity |
| Renovation schedule | Release channel, maintenance window |
| Shops | Kubernetes workloads (Deployments, Services) |

> ⚠️ **Where the analogy breaks:** a mall closes for the night. A cluster is never "closed". Upgrades happen while apps run, so your apps must be built to survive a node being drained.

## 🤔 Why does this matter at scale?

- Someone changes the **subnet** in code. Terraform plans to **replace the cluster**. All workloads vanish.
- The cluster and the apps are in one apply. The apply fails halfway: the Kubernetes provider needs the cluster, but the cluster is being replaced. State is now confusing.
- A node image upgrade rolls in the middle of the business day and drops traffic.
- The default node service account has editor rights. A compromised Pod can read every secret in the project.
- The control plane endpoint is open to the whole internet.
- A version jump nobody planned breaks a deprecated API and your CI deploys start failing.

## ⚡ In one minute

- Create the **cluster** and **node pools** as separate resources.
- Make nodes **private**. Restrict the API endpoint to **authorized networks**.
- Use **Workload Identity**, never node service account keys or broad node scopes.
- Pick a **release channel** and a **maintenance window**. Let Google do upgrades.
- Set **`deletion_protection`** and know which fields force **replacement**.
- Keep **cluster infrastructure** and **in-cluster workloads** in **separate stacks**.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Control plane** | The API server and brain of Kubernetes. Google runs it. |
| **Node pool** | A group of identical VMs that run your Pods. |
| **Private cluster** | Nodes have only internal IPs. |
| **Authorized networks** | The list of IP ranges allowed to call the control plane endpoint. |
| **VPC-native** | Pods and Services get real VPC IP ranges (secondary ranges). |
| **Workload Identity** | Links a Kubernetes service account to a Google service account, with no keys. |
| **Release channel** | RAPID, REGULAR, STABLE or EXTENDED. Google picks versions and upgrade timing for you. |
| **Maintenance window** | The time slot when upgrades may start. |
| **Surge upgrade** | Add a new node first, then drain an old one. |
| **Taint and toleration** | A "keep out unless invited" mark on nodes, and a pass on Pods. |
| **Autopilot** | A GKE mode where Google manages nodes too. You pay per Pod. |
| **Zonal / regional cluster** | Control plane in one zone, or spread across a region. |

## 🛠️ Before you start

This module **assumes you already know**:

- Kubernetes basics: Pods, Deployments, Services, namespaces, `kubectl`.
- Terraform basics and `lifecycle` rules (module 07).
- VPC, subnets and Cloud NAT concepts (module 12).
- Providers and authentication (module 08) and IAM basics (module 14).

You need Terraform `>= 1.9`, `gcloud` logged in, `kubectl` and the GKE auth plugin (`gcloud components install gke-gcloud-auth-plugin` or your package manager's version), and a **sandbox project**.

💰 **Cost:** one zonal cluster, one `e2-medium` node, and Cloud NAT. Google gives a free tier that covers the management fee of one zonal cluster per billing account, but node VMs and NAT are billed. Roughly a few cents to about ten cents per hour. Check the GKE pricing page. **Destroy at the end.**

The code is in this folder (`main.tf` and friends).

## 1. The cluster: control plane only

```hcl
resource "google_container_cluster" "main" {
  name     = var.cluster_name
  location = var.location

  network    = google_compute_network.gke.id
  subnetwork = google_compute_subnetwork.gke.id

  remove_default_node_pool = true
  initial_node_count       = 1

  deletion_protection = var.deletion_protection
  # ...
}
```

Line by line:

- `location` can be a **zone** (zonal cluster) or a **region** (regional cluster). A zonal control plane is cheaper and is **unavailable while it upgrades**. A regional one stays up.
- `remove_default_node_pool = true` with `initial_node_count = 1`: GKE refuses to make a cluster with no nodes, so it makes one throwaway pool, then Terraform deletes it. You then manage real pools as their own resources.
- `deletion_protection`: when `true`, Terraform will not delete the cluster, and any plan that would **replace** it fails at apply. In the provider's current major version this defaults to `true`. We expose it as a variable and pass `false` only in the sandbox.

> 💡 Why separate node pools? Pools in the cluster resource (an embedded `node_pool` block) are tied to the cluster. Changes to them can force trouble, and you cannot add `lifecycle` rules per pool. Separate `google_container_node_pool` resources can be added, changed and removed on their own.

## 2. Private by design

```hcl
private_cluster_config {
  enable_private_nodes    = true
  enable_private_endpoint = false
}

master_authorized_networks_config {
  dynamic "cidr_blocks" {
    for_each = var.authorized_networks

    content {
      display_name = cidr_blocks.key
      cidr_block   = cidr_blocks.value
    }
  }
}
```

- `enable_private_nodes = true`: nodes have **no public IP**. They need Cloud NAT to pull images from the internet (our code has a router and NAT). For Google's own registries, `private_ip_google_access = true` on the subnet helps.
- `enable_private_endpoint = false`: the control plane keeps a public address. That is simple, but **only networks in `authorized_networks` can reach it**.
- `enable_private_endpoint = true` would make the control plane internal only. Then CI and humans need a route in (VPN, bastion, a proxy, or a runner inside the VPC). Stricter, but your pipeline must be designed for it.
- With an **empty** authorized list, nobody from the internet can call the API. For access from your laptop, pass your own address with a `/32`.

VPC-native networking (the `ip_allocation_policy` with secondary ranges) is the default and the only sensible choice now. **Plan the ranges at the start**: pod and service ranges cannot be shrunk later, and running out of Pod IPs stops scaling. Module 12 shows how to plan ranges with `cidrsubnet`.

## 3. Node pools as separate resources

```hcl
resource "google_container_node_pool" "general" {
  name     = "general"
  cluster  = google_container_cluster.main.id
  location = google_container_cluster.main.location

  initial_node_count = 1

  autoscaling {
    min_node_count = 1
    max_node_count = 2
  }

  upgrade_settings {
    strategy        = "SURGE"
    max_surge       = 1
    max_unavailable = 0
  }

  lifecycle {
    ignore_changes = [initial_node_count]
  }
}
```

- `autoscaling`: the cluster autoscaler adds or removes nodes. The numbers are per zone for a regional cluster. Check the docs on `total_min_node_count` and `location_policy` if you need totals.
- `upgrade_settings` with `SURGE`, `max_surge = 1`, `max_unavailable = 0`: during an upgrade, add one new node first. Then drain an old one. Capacity never drops. The cost is one extra node for a while.
- `ignore_changes = [initial_node_count]`: the autoscaler changes the real node count, so Terraform must not try to set it back. Without this you get permanent drift.

Our second pool is for **batch** work:

```hcl
node_config {
  spot = var.spot_nodes

  taint {
    key    = "workload"
    value  = "batch"
    effect = "NO_SCHEDULE"
  }
}
```

- `spot = true`: Spot VMs are cheap and can be taken away at any time. Good for work that can restart.
- The **taint** keeps ordinary Pods off these nodes. Only Pods with a matching **toleration** (and usually a node selector) land here.
- `min_node_count = 0` lets the pool scale to zero when nothing runs.

Why more than one pool? Different machine types, Spot versus on-demand, GPU nodes, and **different upgrade behavior**. Isolation also gives a smaller blast radius when one pool breaks.

### Node identity

```hcl
resource "google_service_account" "nodes" {
  account_id   = "${var.cluster_name}-nodes"
  display_name = "GKE nodes (least privilege)"
}

resource "google_project_iam_member" "nodes_default" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}
```

Without a custom node service account, nodes use the default Compute service account, which often has the **editor** role. Every Pod that can reach the node's metadata server could use it. A dedicated service account with only what nodes need (logs, metrics, pulling images) fixes that. Add `roles/artifactregistry.reader` if you pull from Artifact Registry in the same project (check which roles your setup needs).

## 4. Workload Identity: no keys, one door per workload

```hcl
workload_identity_config {
  workload_pool = "${var.project_id}.svc.id.goog"
}

resource "google_service_account_iam_member" "workload_identity" {
  service_account_id = google_service_account.workload.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${var.workload_namespace}/${var.workload_ksa}]"
}
```

Line by line:

- `workload_pool`: turns on Workload Identity for the cluster. The pool name is always `PROJECT_ID.svc.id.goog`.
- The `member` string is `serviceAccount:POOL[NAMESPACE/KSA_NAME]`. It reads "the Kubernetes service account `demo-app` in namespace `demo`".
- `roles/iam.workloadIdentityUser` on the **Google** service account lets that Kubernetes account act as it.
- Then in Kubernetes (not in this stack), the service account carries an annotation `iam.gke.io/gcp-service-account: GSA_EMAIL`.
- Nodes use `workload_metadata_config { mode = "GKE_METADATA" }` so Pods get their own identity from the GKE metadata server instead of the node's identity.

The flow:

```text
Pod -> metadata server (GKE) -> "which KSA is this Pod?" -> checks the IAM binding
    -> returns a short-lived token for the Google service account
```

GKE also supports granting roles **directly** to the Kubernetes service account's federated principal (no Google service account in the middle). That can reduce moving parts. Check the current GKE docs to decide.

## 5. Release channels, maintenance windows, upgrade safety

```hcl
release_channel {
  channel = var.release_channel
}

maintenance_policy {
  recurring_window {
    start_time = "2026-01-03T03:00:00Z"
    end_time   = "2026-01-03T09:00:00Z"
    recurrence = "FREQ=WEEKLY;BYDAY=SA,SU"
  }
}
```

**Release channels** decide how fast you get new versions:

| Channel | Meaning |
|---|---|
| RAPID | Newest. Earliest access, least proven. Good for a canary cluster. |
| REGULAR | Balanced. The usual default. |
| STABLE | Slower, more proven. Common for production. |
| EXTENDED | Longer support for a version (may cost extra). Check the docs. |

How upgrades work:

1. Google upgrades the **control plane** first, on its schedule, inside your maintenance window (or outside it for urgent security fixes).
2. **Node pools** with `auto_upgrade = true` follow. A node can only be up to a limited number of minor versions behind the control plane (the "skew" rule). Check the docs for the exact rule.
3. With **surge** settings, one or a few nodes upgrade at a time.

Your jobs as the owner:

- **Pick a window** away from peak traffic. Add **maintenance exclusions** (a block in the policy; check the docs) for freeze periods such as a big launch.
- **Make workloads upgrade-proof.** Each Deployment needs more than one replica, a **PodDisruptionBudget**, readiness probes and a sensible termination grace period. Without them, draining a node is an outage.
- **Watch deprecations.** Kubernetes removes old API versions. GKE shows deprecation insights. Fix manifests **before** the control plane crosses the removal version.
- **Stagger environments.** Dev on RAPID or REGULAR, prod on STABLE. Problems show up in dev first.

When you want more control, node pools support a **blue-green** upgrade strategy (a `blue_green_settings` block; check the docs): a whole new set of nodes comes up, traffic moves over, and the old set stays for a while so you can roll back. It costs double during the upgrade.

## 6. Avoiding cluster recreation

Some settings can be changed in place. Others force a **replacement**: the plan says `# forces replacement` and the cluster is deleted and rebuilt. Typical forced-replacement fields (the provider docs and `terraform plan` are the source of truth):

| Field | In place? |
|---|---|
| `name` | Replace |
| `location` (zone to region, or another zone) | Replace |
| `network`, `subnetwork` | Replace |
| `private_cluster_config` (some fields) | Often replace |
| `ip_allocation_policy` ranges | Replace |
| `enable_autopilot` | Replace |
| `release_channel` | In place |
| `master_authorized_networks_config` | In place |
| `maintenance_policy` | In place |
| Node pool settings such as machine type | A change **recreates the node pool** (nodes get replaced) |

How to protect yourself:

- `deletion_protection = true` (our default). A replace will fail at apply time instead of wiping the cluster.
- `lifecycle { prevent_destroy = true }` on the cluster for important environments. Terraform then fails at **plan** time, which is earlier and safer.
- **Read every plan** for `forces replacement` on the cluster. Add a CI policy check for it (module 17).
- Use **node pool replacement** instead of cluster replacement: create a new pool, cordon and drain the old one (Kubernetes does this when a pool is replaced with surge settings), and delete the old pool.
- For true migrations (moving to a new network, say), build a **new cluster beside the old one** and move traffic. Do not force a replace on the live cluster.

> 💡 About embedded `node_pool` blocks and `initial_node_count`: in older code you may see them in the cluster. Changing them can force trouble. Our `ignore_changes = [initial_node_count]` on the cluster stops a classic false diff after the default pool is removed.

## 7. Why not create the cluster and its workloads in one apply?

It is tempting:

```hcl
# DON'T do this in one stack
resource "google_container_cluster" "main" { ... }

provider "kubernetes" {
  host  = "https://${google_container_cluster.main.endpoint}"
  token = data.google_client_config.default.access_token
  # ...
}

resource "kubernetes_namespace" "app" { ... }
```

Why it hurts:

1. **Chicken and egg.** The provider needs the cluster's address **at plan time**. On the first run it does not exist yet. On later runs, if the cluster is replaced, the provider's connection details change halfway through the apply.
2. **Blast radius.** A change in the app layer needs a refresh of the whole cluster, and an error in the app layer can block cluster work.
3. **Different owners and speeds.** The platform team changes clusters monthly. App teams ship daily. One state and one lock make them wait for each other.
4. **Destroy order.** Destroying the cluster first leaves state entries for resources that no longer exist.
5. **Credentials.** The Kubernetes provider uses powerful cluster-admin credentials inside the same pipeline that creates the cluster.

The better pattern is **two stacks** (or more):

```text
stack: gke-cluster         stack: cluster-addons / apps
  network, cluster,   -->    kubernetes + helm providers
  node pools, IAM            read the cluster with a data source
  outputs: name, location
```

In the second stack:

```hcl
data "google_client_config" "default" {}

data "google_container_cluster" "main" {
  name     = var.cluster_name
  location = var.cluster_location
}

provider "kubernetes" {
  host                   = "https://${data.google_container_cluster.main.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(data.google_container_cluster.main.master_auth[0].cluster_ca_certificate)
}
```

Here the cluster already exists when the stack plans, so the provider connects cleanly.

Even better for app delivery: do not use Terraform at all for application manifests. Use **GitOps** (Argo CD or Flux), or Helm releases in a separate pipeline. Terraform keeps the **platform** (cluster, pools, identity, a small set of add-ons such as the GitOps controller), and the GitOps tool keeps the **apps**. Module 10 covers the hand-off patterns.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| **Autopilot** | No node management. Per-Pod billing. Secure defaults. | Fewer knobs (some privileged workloads, special hardware limits). | Most teams without special node needs |
| **Standard** | Full control of pools, machines, kernels, GPUs. | You manage pools and sizing. | Special hardware, strict tuning, cost control |
| Zonal cluster | Cheap. | Control plane down during upgrades. One zone failure takes it out. | Dev and test |
| **Regional cluster** | Highly available control plane and nodes across zones. | More node cost (nodes in each zone). | Production |
| Public endpoint with authorized networks | Easy access for CI and humans. | Still an internet-facing API. | Teams without private connectivity |
| **Private endpoint** | No public API. | Needs VPN, bastion or in-VPC runners. | Regulated or high-risk setups |
| Single big cluster | Cheap to run. Easy sharing. | Large blast radius, noisy neighbors, upgrade risk for everyone. | Small orgs |
| Cluster per environment or domain | Isolated upgrades and blast radius. | More clusters to manage and pay for. | Most production setups |
| Terraform for apps | One tool. | Slow, tight coupling, drift fights. | Rarely; small add-ons only |
| GitOps for apps | Fast, pull-based, drift fixed continuously. | Another system. | Default for application delivery |

### Failure modes and blast radius

- **Cluster replaced:** all workloads and, without backups, all in-cluster state are lost. Mitigate with deletion protection, `prevent_destroy`, plan policy checks, and a documented migration approach.
- **Bad upgrade:** workloads break after a Kubernetes API removal or a node image change. Mitigate with STABLE on prod, dev first, deprecation checks, PodDisruptionBudgets and a freeze window.
- **IP exhaustion:** the Pod range fills and nodes cannot scale. Mitigate with a generous plan up front (a `/16` for Pods is common).
- **NAT port exhaustion:** private nodes making many outbound connections run out of NAT ports. Mitigate with more NAT IPs or settings (module 12).
- **Control plane unreachable from CI:** authorized networks changed or a runner IP moved. Keep a tested path for the pipeline.
- **Spot reclaim:** the batch pool disappears. Fine if jobs restart. Not fine for anything stateful.
- **Wrong state split:** a cluster stack and an apps stack that both manage the same namespace fight each other.

### Limits and quotas

- Quotas for CPUs, IPs and persistent disks cap autoscaling. A pool that cannot grow will sit at its maximum and show pending Pods.
- Node count per cluster and Pod count per node have limits. Check the current GKE quotas and limits page. Pod count per node is set by the node's Pod CIDR size.
- API call limits can slow big applies. Keep a single stack small enough to plan in a couple of minutes.

### Security

- Private nodes, authorized networks, Shielded nodes (on in our code), Workload Identity.
- Least-privilege node service account.
- Keep **Binary Authorization**, **Network Policies**, and Pod Security standards in mind. They are not all enabled in our small code. Check the docs for the arguments in your provider version before adding them.
- Do not put kubeconfig or tokens in Terraform state when you can avoid it.
- Limit who can run `terraform apply` on the cluster stack. It holds the keys to the kingdom.

### Cost

- Management fee per cluster (with a free tier for one zonal or Autopilot cluster per billing account; check the current terms).
- Regional clusters multiply node count by the number of zones.
- Spot for batch and dev. Autoscale to the minimum that works.
- Idle dev clusters are the classic waste. Schedule them off or destroy and rebuild (this is what Terraform is good at).
- Load balancers created by Kubernetes Services cost money and **are not in your Terraform state**. Delete workloads before destroying the cluster, or they can leave orphaned resources.

### Anti-patterns

- Cluster and workloads in one apply.
- Default node service account.
- Open API endpoint.
- Embedded node pools, no `ignore_changes` on autoscaled counts.
- `latest` upgrades by hand on a Friday.
- One pool for everything.
- Static (manual) versions with no upgrade plan. The cluster falls out of support and gets force-upgraded.
- Storing application config in the cluster stack.

### What big teams do

- A **cluster module** owned by a platform team with safe defaults, exposed as a few inputs.
- Separate stacks: network, cluster, add-ons, and apps (apps through GitOps).
- A fleet of clusters per environment and region, upgraded in a staged order through release channels.
- CI checks that fail plans which contain `forces replacement` on clusters.
- Runbooks for node pool replacement and for cluster migration.

## 🧪 Hands-on

> 💰 Small cost. Cluster creation takes about 10 to 15 minutes. Replace `YOUR_PROJECT_ID`.

1. **Init and validate.**

   ```bash
   terraform init
   terraform validate
   ```

   ✅ You should see `Success! The configuration is valid.`

2. **Find your public IP** so you can reach the control plane:

   ```bash
   MYIP=$(curl -s https://ifconfig.me)
   echo $MYIP
   ```

3. **Plan.** Sandbox settings: no deletion protection, and your IP as the only authorized network.

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID -var deletion_protection=false -var "authorized_networks={home=\"$MYIP/32\"}"
   ```

   ✅ You should see about 15 resources to add: network, subnet, router, NAT, service accounts, the cluster, two node pools, and an IAM binding for Workload Identity.

4. **Apply** with the same `-var` flags and `apply`. Type `yes`. Wait.

   ✅ You should see the output `get_credentials_command`.

   **What just happened?** Terraform built the network, then the cluster. GKE created a temporary default pool, then Terraform removed it and created the `general` and `batch` pools. The batch pool starts with zero nodes.

5. **Connect and look.**

   ```bash
   $(terraform output -raw get_credentials_command)
   kubectl get nodes -o wide
   ```

   ✅ You should see one node with an **internal** IP only (no external IP).

   ```bash
   kubectl get nodes --show-labels | grep pool=
   kubectl describe node | grep -i taint
   ```

   The general node has label `pool=general` and no taint. (The batch pool has no nodes yet, so no tainted node shows.)

6. **Try a Pod that needs the batch pool** to see the taint and scale-from-zero work:

   ```bash
   kubectl run batch-test --image=busybox --restart=Never \
     --overrides='{"spec":{"nodeSelector":{"pool":"batch"},"tolerations":[{"key":"workload","value":"batch","effect":"NoSchedule"}]}}' \
     -- sleep 60
   kubectl get pod batch-test -w
   ```

   ✅ The Pod starts Pending, then the autoscaler adds a batch node (this takes a few minutes) and the Pod runs.

   **What just happened?** The Pod's node selector and toleration matched the batch pool. Because that pool was at zero, the cluster autoscaler created a Spot node.

7. **See a replacement coming (plan only).** Try changing the location:

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID -var deletion_protection=false -var location=us-central1-b -var "authorized_networks={home=\"$MYIP/32\"}"
   ```

   ✅ You should see `google_container_cluster.main must be replaced` and the node pools replaced too. **Do not apply.** This is the picture to remember: a one-word change deletes the cluster.

8. **Remember the safety net.** In a real environment the cluster is created with `deletion_protection = true` (the default here). Then even if someone applies a plan like step 7 by mistake, GKE refuses to delete the cluster and the apply fails instead of wiping it. Our sandbox turned it off only so that cleanup works.

## 🧹 Clean up

Delete anything you put in the cluster first, so Google-created load balancers do not linger:

```bash
kubectl delete pod batch-test --ignore-not-found
terraform destroy -var project_id=YOUR_PROJECT_ID -var deletion_protection=false -var "authorized_networks={home=\"$MYIP/32\"}"
```

✅ You should see `Destroy complete!`. If destroy complains about `deletion_protection`, you applied with protection on. Apply once with `-var deletion_protection=false` (it updates the flag in place), then destroy. Finally, check the console for leftover load balancers, disks or addresses.

## ⚠️ Common mistakes

1. Changing network or subnet fields on a live cluster and accepting a replace.
2. No `ignore_changes` for autoscaled node counts.
3. Using the default node service account.
4. Forgetting Cloud NAT for private nodes (image pulls hang).
5. Empty authorized networks, then wondering why `kubectl` times out.
6. Pod IP range too small.
7. Creating the cluster and the Kubernetes provider resources in one apply.
8. No PodDisruptionBudgets, so upgrades cause downtime.
9. Pinning a static version with no upgrade plan.
10. Destroying a cluster with live Services of type LoadBalancer.

## ✅ Check yourself

**Practitioner**

1. Why `remove_default_node_pool = true`?

<details><summary>Answer</summary>
GKE needs at least one node pool at creation. We let it create one, remove it, and manage real pools as separate resources with their own settings and lifecycle.
</details>

2. What does `ignore_changes = [initial_node_count]` protect against on an autoscaled pool?

<details><summary>Answer</summary>
Permanent drift. The autoscaler changes the real node count. Without the rule, Terraform sees a difference on every plan and tries to reset it.
</details>

3. How does a Pod get Google permissions without a key?

<details><summary>Answer</summary>
Workload Identity. The cluster has a workload pool. A Google service account grants `roles/iam.workloadIdentityUser` to a specific Kubernetes service account. The Kubernetes service account is annotated with the Google account. Pods get short-lived tokens from the GKE metadata server.
</details>

4. A plan says the cluster `must be replaced`. What do you do?

<details><summary>Answer</summary>
Stop. Find which argument forced it. Revert it, or plan a migration (new cluster beside the old one, move traffic, then remove the old). Never accept it on a live cluster. Add deletion protection and a policy check so it cannot slip through.
</details>

**Architect**

5. How do you structure Terraform for 20 teams deploying to shared clusters?

<details><summary>Answer</summary>
A platform team owns network and cluster stacks (module with safe defaults, regional clusters per environment, staged channels). Add-ons live in a separate stack. Teams deploy apps with GitOps into their own namespaces, with namespace-scoped RBAC and Workload Identity per app. Quotas, policies and cost labels are enforced at the platform level. Teams never run Terraform against the cluster stack.
</details>

6. When do you choose Autopilot over Standard?

<details><summary>Answer</summary>
When you want less node operations and secure defaults, and your workloads fit the Autopilot constraints. Choose Standard for special hardware, privileged or unusual workloads, or when fine cost control through pool tuning pays off.
</details>

## 🎤 Interview questions

<details><summary>1. Why put the cluster and the Kubernetes resources in different Terraform states?</summary>

The Kubernetes provider needs cluster details at plan time, so a one-apply design breaks on first create and on replacement. Separate stacks also give different owners, different change speeds and a smaller blast radius.
</details>

<details><summary>2. How do you make GKE upgrades safe?</summary>

Release channels with staged environments, maintenance windows and exclusions, surge or blue-green node upgrades, PodDisruptionBudgets and multiple replicas, deprecation checks before upgrades, and monitoring during the rollout.
</details>

<details><summary>3. What is a private cluster, and is the endpoint private too?</summary>

Private nodes have only internal IPs. The control plane endpoint can be public (restricted by authorized networks) or private only. They are separate settings.
</details>

<details><summary>4. What changes force a GKE cluster to be recreated, and how do you guard against it?</summary>

Name, location, network and subnet, IP allocation ranges, autopilot mode and some private cluster fields. Guard with `deletion_protection`, `prevent_destroy`, plan review and CI policy checks for replacements.
</details>

<details><summary>5. Why a dedicated node service account?</summary>

The default Compute service account is often too powerful. A dedicated one with only the needed roles limits what a compromised node or Pod can do.
</details>

<details><summary>6. How does Terraform interact with the cluster autoscaler?</summary>

Terraform sets min and max. The autoscaler owns the live count. Use `ignore_changes` on `initial_node_count` (and avoid setting `node_count`) so the two do not fight.
</details>

## 📚 Official docs

- GKE overview: https://cloud.google.com/kubernetes-engine/docs/concepts/kubernetes-engine-overview
- Private clusters: https://cloud.google.com/kubernetes-engine/docs/concepts/private-cluster-concept
- Workload Identity Federation for GKE: https://cloud.google.com/kubernetes-engine/docs/concepts/workload-identity
- Release channels: https://cloud.google.com/kubernetes-engine/docs/concepts/release-channels
- Maintenance windows and exclusions: https://cloud.google.com/kubernetes-engine/docs/concepts/maintenance-windows-and-exclusions
- Node pool upgrade strategies: https://cloud.google.com/kubernetes-engine/docs/concepts/node-pool-upgrade-strategies
- Provider `google_container_cluster`: https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_cluster
- Provider `google_container_node_pool`: https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_node_pool

**Previous:** [14-gcp-iam-and-storage-governance](../14-gcp-iam-and-storage-governance/Readme.md)  |  **Next:** [16-testing-terraform](../16-testing-terraform/Readme.md)
