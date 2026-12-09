provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "container" {
  service            = "container.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "compute" {
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

# --- Network -----------------------------------------------------------
resource "google_compute_network" "gke" {
  name                    = "tf-gke-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.compute]
}

resource "google_compute_subnetwork" "gke" {
  name                     = "tf-gke-subnet"
  region                   = var.region
  network                  = google_compute_network.gke.id
  ip_cidr_range            = "10.30.0.0/24"
  private_ip_google_access = true

  # Extra ranges for Pods and Services (VPC-native cluster).
  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.31.0.0/16"
  }
  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.32.0.0/20"
  }
}

# Private nodes have no public IP, so they need Cloud NAT to pull images.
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

# --- Node service account ---------------------------------------------
resource "google_service_account" "nodes" {
  account_id   = "tf-gke-nodes"
  display_name = "GKE nodes (least privilege)"
}

resource "google_project_iam_member" "nodes_default" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

# --- Cluster (control plane only) -------------------------------------
resource "google_container_cluster" "main" {
  name     = var.cluster_name
  location = var.zone # a zone = zonal cluster (cheaper)

  network    = google_compute_network.gke.id
  subnetwork = google_compute_subnetwork.gke.id

  # We manage nodes in a separate node pool.
  # GKE needs one pool to create the cluster, so we make one and delete it.
  remove_default_node_pool = true
  initial_node_count       = 1

  # Lets "terraform destroy" delete the cluster. Fine for learning.
  deletion_protection = false

  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  # Private nodes: no public IPs on the VMs.
  # The control plane keeps a public address so you can run kubectl from home.
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
    master_ipv4_cidr_block  = "172.16.0.0/28"
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  release_channel {
    channel = "REGULAR"
  }

  depends_on = [google_project_service.container]
}

# --- Node pool (the worker machines) ----------------------------------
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

    labels = {
      purpose = "terraform-learning"
    }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
