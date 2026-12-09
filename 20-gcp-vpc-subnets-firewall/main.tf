provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "compute" {
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

# A custom-mode VPC: we create the subnets ourselves.
resource "google_compute_network" "main" {
  name                    = "tf-learning-vpc"
  auto_create_subnetworks = false

  depends_on = [google_project_service.compute]
}

resource "google_compute_subnetwork" "app" {
  name          = "tf-learning-app"
  region        = var.region
  network       = google_compute_network.main.id
  ip_cidr_range = "10.10.0.0/24"
}

resource "google_compute_subnetwork" "db" {
  name                     = "tf-learning-db"
  region                   = var.region
  network                  = google_compute_network.main.id
  ip_cidr_range            = "10.10.1.0/24"
  private_ip_google_access = true
}

# Allow machines inside the VPC to talk to each other.
resource "google_compute_firewall" "allow_internal" {
  name      = "tf-learning-allow-internal"
  network   = google_compute_network.main.name
  direction = "INGRESS"
  priority  = 1000

  source_ranges = ["10.10.0.0/16"]

  allow {
    protocol = "tcp"
  }
  allow {
    protocol = "udp"
  }
  allow {
    protocol = "icmp"
  }
}

# Allow SSH only from Google's IAP range (safer than the whole internet).
resource "google_compute_firewall" "allow_iap_ssh" {
  name      = "tf-learning-allow-iap-ssh"
  network   = google_compute_network.main.name
  direction = "INGRESS"

  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["ssh-iap"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# Allow web traffic only to machines tagged "web".
resource "google_compute_firewall" "allow_web" {
  name      = "tf-learning-allow-web"
  network   = google_compute_network.main.name
  direction = "INGRESS"

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["web"]

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}
