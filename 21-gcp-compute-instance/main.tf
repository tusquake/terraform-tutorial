provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "compute" {
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

# A small network just for this module, so it works on its own.
resource "google_compute_network" "main" {
  name                    = "tf-vm-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.compute]
}

resource "google_compute_subnetwork" "main" {
  name          = "tf-vm-subnet"
  region        = var.region
  network       = google_compute_network.main.id
  ip_cidr_range = "10.20.0.0/24"
}

resource "google_compute_firewall" "allow_iap_ssh" {
  name          = "tf-vm-allow-iap-ssh"
  network       = google_compute_network.main.name
  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["ssh-iap"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# The VM runs as its own service account, not the powerful default one.
resource "google_service_account" "vm" {
  account_id   = "tf-vm-sa"
  display_name = "Service account for the tutorial VM"
}

resource "google_compute_instance" "vm" {
  name         = "tf-learning-vm"
  zone         = var.zone
  machine_type = var.machine_type
  tags         = ["ssh-iap"]

  labels = {
    purpose = "terraform-learning"
  }

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.main.id
    # No access_config block means: no public IP.
  }

  service_account {
    email  = google_service_account.vm.email
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = <<-EOT
    #!/bin/bash
    echo "hello from terraform" > /tmp/hello.txt
  EOT

  # Allows Terraform to stop the VM to change its size.
  allow_stopping_for_update = true
}
