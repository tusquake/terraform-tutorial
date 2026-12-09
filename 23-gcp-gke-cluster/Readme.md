# GCP: GKE Cluster  🏗️

You will create a small, private-node Kubernetes cluster on Google Kubernetes Engine (GKE) with Terraform. The control plane and the nodes are defined **separately**, the way real teams do it.

> 💸 **Cost warning.** GKE is the first module here that costs real money. One zonal cluster with one `e2-medium` node, plus Cloud NAT, is roughly a few US dollars per day (prices change, check the Google Cloud pricing page). A zonal Standard cluster may qualify for the monthly free-tier management credit, but the node VM and NAT are never free. **Run the destroy steps at the end of this module the same day.**

## 🧠 The big idea (real-world analogy)

Think of **a food court**.

- The **operator** (Google) runs the building, power and head office. That is the **control plane**.
- You rent **kitchens** (nodes) and cook your **dishes** (Pods).
- The kitchens have **no street entrance** (private nodes). Food and supplies come through a **service door** that only the operator controls (Cloud NAT for outgoing traffic).
- The rented kitchens are managed as a **group** (node pool), separate from the head office.

| Real world | Terraform / GCP |
|---|---|
| Food-court head office | `google_container_cluster` (control plane) |
| A group of rented kitchens | `google_container_node_pool` |
| Kitchens without a street door | Private nodes (`enable_private_nodes = true`) |
| Service door for deliveries | Cloud NAT (`google_compute_router_nat`) |
| Staff badge for the kitchens | Node **service account** |
| Address ranges for dishes and menus | Pod and Service **secondary ranges** |

> ⚠️ **Where the analogy breaks:** you cannot walk into the head office, but your `kubectl` commands do reach it. In this module the control plane keeps a public address (protected by Google login), while the **nodes** are private.

## 🤔 Why do we need this?

Making a cluster by clicking or by one long `gcloud` command works, but:

- Nobody can review what was chosen (private? which network? which size?).
- Node settings and cluster settings get mixed up, so changing a node size can rebuild the whole cluster.
- Nodes get public IPs and the default over-powered service account by accident.
- Cleaning up is manual and easy to forget, and clusters cost money.

Terraform gives a clear, reviewable, destroyable definition. Splitting the cluster and node pool means you can resize or replace nodes **without touching the control plane**.

## ⚡ In one minute

- A GKE cluster has two parts: a **control plane** (Google runs it) and **nodes** (VMs you pay for).
- We create the cluster with `remove_default_node_pool = true` and add our **own** `google_container_node_pool`.
- **Private nodes** have no public IP. They need **Cloud NAT** to pull container images.
- A **VPC-native** cluster uses secondary IP ranges for Pods and Services.
- Nodes run as a **dedicated service account** with minimal rights.
- A **zonal** cluster (one zone) is cheaper than a **regional** one (copies in several zones).
- `deletion_protection = false` is needed so `terraform destroy` works. Keep it `true` for real clusters.

## 🧱 What you will build

```
VPC tf-gke-vpc
 └── subnet 10.30.0.0/24
      ├── secondary "pods"      10.31.0.0/16
      └── secondary "services"  10.32.0.0/20
 Cloud Router + Cloud NAT  (lets private nodes reach the internet)

GKE cluster tf-learning-gke  (zonal: us-central1-a, REGULAR channel)
 ├── control plane  (Google runs it, private nodes mode)
 └── node pool main-pool: 1 x e2-medium, service account tf-gke-nodes
```

Eleven resources in total (APIs, network, subnet, router, NAT, service account, IAM role, cluster, node pool).

## 📖 Words you'll see

- **GKE**: Google Kubernetes Engine, Kubernetes that Google helps run.
- **Control plane**: the cluster's brain. Google manages it.
- **Node / node pool**: a worker VM / a group of identical worker VMs.
- **Private node**: a node with no public IP address.
- **Cloud NAT**: lets private machines make outgoing connections to the internet.
- **VPC-native**: a cluster where Pods get real VPC IP addresses from a secondary range.
- **Secondary range**: an extra IP block attached to a subnet, used for Pods and Services.
- **Zonal / regional**: one zone, or copies across several zones.
- **Release channel**: how fast the cluster gets new Kubernetes versions (`RAPID`, `REGULAR`, `STABLE`).
- **Workload Identity**: a safe way for Pods to act as a Google service account, with no key files.

For the Kubernetes side (kubectl, Pods, Services, Autopilot vs Standard, node pools, private clusters), see the kubernetes-tutorial GKE modules: "GKE overview and architecture", "Create your first GKE cluster", "GKE node pools and autoscaling", and "GKE VPC-native networking and private clusters".

## 🛠️ Before you start

- Modules 19 to 22 done: ADC login, `project_id`.
- `kubectl` installed (`kubectl version --client`).
- `gcloud` installed. You may also need the GKE auth plugin: `gcloud components install gke-gcloud-auth-plugin` (or `brew install` it, depending on how you installed gcloud).
- Your user needs rights to create clusters and service accounts (**Editor** or **Owner** on the sandbox).
- **Cost: real, not free. Destroy at the end.** Cluster creation takes about 5 to 10 minutes.

## 🔧 Concept 1: why remove the default node pool

```hcl
resource "google_container_cluster" "main" {
  name     = var.cluster_name
  location = var.zone

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false
  # ...
}
```

- `location = var.zone` (a zone) creates a **zonal** cluster. A region here would create a **regional** one.
- A cluster must start with at least one node pool. So Terraform creates a temporary one (`initial_node_count = 1`) and immediately removes it (`remove_default_node_pool = true`).
- Why bother? A node pool inside the cluster block is hard to change later. A separate `google_container_node_pool` can be resized or replaced alone.
- `deletion_protection = false` lets you destroy the cluster. The default is `true` for safety.

## 🔧 Concept 2: network and secondary ranges

```hcl
resource "google_compute_subnetwork" "gke" {
  name                     = "tf-gke-subnet"
  ip_cidr_range            = "10.30.0.0/24"
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.31.0.0/16"
  }
  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.32.0.0/20"
  }
}
```

- The main range (`10.30.0.0/24`) is for the **node VMs**.
- `pods` is a big block, because every Pod gets its own IP.
- `services` holds the virtual IPs of Kubernetes Services.
- Ranges must not overlap each other or anything else you connect to.

The cluster names them:

```hcl
ip_allocation_policy {
  cluster_secondary_range_name  = "pods"
  services_secondary_range_name = "services"
}
```

## 🔧 Concept 3: private nodes and Cloud NAT

```hcl
private_cluster_config {
  enable_private_nodes    = true
  enable_private_endpoint = false
  master_ipv4_cidr_block  = "172.16.0.0/28"
}
```

- `enable_private_nodes = true`: nodes get **no** public IP, which shrinks the attack surface.
- `enable_private_endpoint = false`: the control plane keeps a public address, so you can run `kubectl` from your laptop. Setting it to `true` would need a VPN or bastion.
- `master_ipv4_cidr_block`: a small private range (`/28`) used by Google to connect to the control plane. It must not overlap your other ranges.

Because nodes have no public IP, they cannot pull images from the internet by themselves. **Cloud NAT** fixes that:

```hcl
resource "google_compute_router" "gke" {
  name    = "tf-gke-router"
  region  = var.region
  network = google_compute_network.gke.id
}

resource "google_compute_router_nat" "gke" {
  name                               = "tf-gke-nat"
  router                             = google_compute_router.gke.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}
```

- A **router** is required by NAT.
- `AUTO_ONLY` lets Google pick the outside IP addresses.
- NAT only handles **outgoing** connections. Nobody on the internet can start a connection to a node.

> 🔒 In real projects also set `master_authorized_networks_config` to limit which IPs can reach the control plane. We skip it here to keep the code short.

## 🔧 Concept 4: a least-privilege node service account

```hcl
resource "google_service_account" "nodes" {
  account_id   = "tf-gke-nodes"
  display_name = "GKE nodes (least privilege)"
}

resource "google_project_iam_member" "nodes_default" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}
```

- Nodes need an identity to write logs and metrics and to pull images.
- Without a custom account, they use the powerful default Compute account. We avoid that.
- `roles/container.defaultNodeServiceAccount` gives only what GKE nodes need.
- To pull images from your own Artifact Registry, you would add a reader role later.

## 🔧 Concept 5: the node pool

```hcl
resource "google_container_node_pool" "main" {
  name       = "main-pool"
  cluster    = google_container_cluster.main.id
  node_count = var.node_count

  node_config {
    machine_type    = var.machine_type
    disk_size_gb    = 30
    disk_type       = "pd-standard"
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
```

- `cluster` links the pool to our cluster.
- `node_count = 1` in a **zonal** cluster means one node in total. (In a regional cluster it means one node per zone, so costs triple.)
- `machine_type = "e2-medium"` has 2 vCPUs and 4 GB RAM, enough for a few small Pods.
- `GKE_METADATA` turns on Workload Identity for Pods on these nodes.
- `auto_repair` replaces unhealthy nodes. `auto_upgrade` keeps them on the cluster's version.

## 🔧 Concept 6: zonal or regional?

| | Zonal (this module) | Regional |
|---|---|---|
| `location` | `us-central1-a` | `us-central1` |
| Control plane | One copy | Three copies |
| Survives a zone outage | No | Yes |
| Node cost | 1 x per `node_count` | 3 x per `node_count` |
| Good for | Learning, dev | Production |

To go regional, set `location = var.region` and expect roughly triple node cost.

## 🧪 Hands-on

Work inside `23-gcp-gke-cluster`.

**Step 1. Set the project and initialize.**

```bash
export TF_VAR_project_id="YOUR_PROJECT_ID"
terraform init
```

✅ `Terraform has been successfully initialized!`

**Step 2. Plan and read it carefully.**

```bash
terraform plan
```

✅ `Plan: 11 to add, 0 to change, 0 to destroy.` Find `enable_private_nodes = true` and `deletion_protection = false` in the output.

**Step 3. Apply (takes about 5 to 10 minutes).**

```bash
terraform apply
```

Type `yes`.

✅ `Apply complete! Resources: 11 added.` and a `get_credentials_command` output.

**Step 4. Connect kubectl.**

```bash
$(terraform output -raw get_credentials_command)
kubectl get nodes -o wide
```

✅ One node in `Ready` status, with **no** value (`<none>`) in the `EXTERNAL-IP` column. That proves the node is private.

**Step 5. Run something and see NAT work.**

```bash
kubectl create deployment hello --image=nginx --replicas=1
kubectl rollout status deployment/hello
kubectl get pods -o wide
```

✅ The Pod becomes `Running`, and its IP is in the `10.31.x.x` range (your Pod range). The image was pulled through Cloud NAT.

**Step 6. Check the cluster details.**

```bash
gcloud container clusters describe tf-learning-gke --zone us-central1-a \
  --format="value(privateClusterConfig.enablePrivateNodes,location)"
```

✅ `True` and `us-central1-a`.

**Step 7. Resize the pool with Terraform only.**

```bash
terraform apply -var node_count=2
```

✅ The plan shows **only** `google_container_node_pool.main` changing (`node_count 1 -> 2`). The cluster is untouched. This is the reason for the separate node pool. If you want to save money, change back with `-var node_count=1` or go straight to clean up.

**What just happened?** Terraform built the network first, then the cluster control plane, then your node pool. The nodes joined with no public IPs, and Cloud NAT let them fetch the nginx image. Because node settings live in their own resource, a node change did not touch the cluster.

## 🧹 Clean up (do not skip)

Delete anything Kubernetes created first, so it cannot leave cloud load balancers behind:

```bash
kubectl delete deployment hello
```

Then destroy everything Terraform made:

```bash
terraform destroy
```

Type `yes`. It takes a few minutes.

✅ `Destroy complete! Resources: 11 destroyed.`

Now confirm nothing is left running:

```bash
gcloud container clusters list --project "$TF_VAR_project_id"
gcloud compute instances list --project "$TF_VAR_project_id"
gcloud compute routers list --project "$TF_VAR_project_id"
```

✅ All three lists are empty (or contain only things you made yourself).

Optional: remove the local `kubectl` entry for the deleted cluster:

```bash
kubectl config get-contexts
kubectl config delete-context CONTEXT_NAME
```

If `terraform destroy` fails on the cluster, you can delete it directly, then run destroy again:

```bash
gcloud container clusters delete tf-learning-gke --zone us-central1-a
```

## ⚠️ Common mistakes

- **Forgetting to destroy.** A cluster left running keeps billing you every hour.
- **Deletion protection error on destroy.** The default for `deletion_protection` is `true`. This module sets it to `false`. Keep that in mind when you copy the code to real projects.
- **Private nodes without Cloud NAT.** Pods stay in `ImagePullBackOff` because nodes cannot reach the internet.
- **Overlapping IP ranges.** Subnet, pods, services and master ranges must all be different.
- **Regional location with a zone-sized `node_count`.** `node_count` is per zone in a regional cluster, so cost multiplies.
- **Putting `node_config` inside the cluster and in the pool.** Use only the separate pool, with `remove_default_node_pool = true`.
- **Using the default Compute service account for nodes.** It is too powerful.
- **Missing `gke-gcloud-auth-plugin`.** `kubectl` complains about an auth plugin. Install it and retry.
- **`kubectl` timing out.** Your control plane is public here, but if you later turn on authorized networks, add your IP to the list.

## ✅ Check yourself

1. Why do we remove the default node pool and add our own?
2. What does `enable_private_nodes = true` do, and what problem does it create?
3. What does Cloud NAT fix?
4. What is the difference between a zonal and a regional cluster for cost?
5. Why give the nodes their own service account?
6. What must you do at the end of this module, and why?

<details>
<summary>Answers</summary>

1. A separate node pool can be resized, replaced or upgraded without changing the cluster. A pool inside the cluster block is hard to change.
2. Nodes get no public IP, which is safer. But they cannot reach the internet to pull images, so you need Cloud NAT.
3. It lets private nodes make **outgoing** connections (for example to pull container images) without having a public IP.
4. Regional keeps three copies of the control plane and runs `node_count` nodes in each of three zones, so it costs more (about three times for nodes). Zonal is cheaper but has no zone-failure protection.
5. To follow least privilege. The default Compute account has broad rights that nodes do not need.
6. Run `terraform destroy` and check no cluster or VM is left. A running cluster keeps billing by the hour.

</details>

## 📚 Official docs

- [google_container_cluster](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_cluster)
- [google_container_node_pool](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_node_pool)
- [google_compute_router_nat](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router_nat)
- [GKE guide for the Google provider](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/using_gke_with_terraform)
- [Terraform: manage resource lifecycle](https://developer.hashicorp.com/terraform/language/block/resource)

**Next:** [24 – Testing: validate, fmt, tflint and terraform test](../24-testing-validate-fmt-tflint-and-terraform-test/Readme.md)
