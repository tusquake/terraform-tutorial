locals {
  web_tag = "${var.name_prefix}-web"
}

resource "google_compute_network" "main" {
  name                    = "${var.name_prefix}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "main" {
  name          = "${var.name_prefix}-subnet"
  region        = var.region
  network       = google_compute_network.main.id
  ip_cidr_range = var.subnet_cidr

  # VMs without a public IP can still reach Google APIs.
  private_ip_google_access = true
}

# VMs have no public IP. Cloud NAT gives them outbound-only internet (apt, updates).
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

# Port 80 from one trusted range, only to VMs carrying the web tag.
resource "google_compute_firewall" "allow_http" {
  name    = "${var.name_prefix}-allow-http"
  network = google_compute_network.main.name

  direction     = "INGRESS"
  source_ranges = [var.web_cidr]
  target_tags   = [local.web_tag]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}

# Google health checkers need to reach port 80 too.
resource "google_compute_firewall" "allow_health_check" {
  name    = "${var.name_prefix}-allow-health-check"
  network = google_compute_network.main.name

  direction     = "INGRESS"
  source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  target_tags   = [local.web_tag]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}

# SSH (22) and a test tunnel to the web port (80) only through Identity-Aware Proxy.
resource "google_compute_firewall" "allow_iap_ssh" {
  name    = "${var.name_prefix}-allow-iap-ssh"
  network = google_compute_network.main.name

  direction     = "INGRESS"
  source_ranges = ["35.235.240.0/20"]
  target_tags   = [local.web_tag]

  allow {
    protocol = "tcp"
    ports    = ["22", "80"]
  }
}
