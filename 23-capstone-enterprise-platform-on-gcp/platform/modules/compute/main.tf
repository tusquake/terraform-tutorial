resource "google_service_account" "web" {
  account_id   = substr("${var.name_prefix}-web", 0, 30)
  display_name = "Web servers for ${var.name_prefix}"
}

resource "google_compute_instance_template" "web" {
  name_prefix  = "${var.name_prefix}-web-"
  machine_type = var.machine_type
  tags         = [var.network_tag]
  labels       = var.labels

  disk {
    source_image = "debian-cloud/debian-12"
    auto_delete  = true
    boot         = true
    disk_size_gb = 10
  }

  network_interface {
    network    = var.network_id
    subnetwork = var.subnet_id

    # No access_config block: the VM has no public IP. Cloud NAT handles outbound traffic.
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    enable-oslogin = "TRUE"
  }

  service_account {
    email  = google_service_account.web.email
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = <<-EOT
    #!/bin/bash
    apt-get update -y
    apt-get install -y nginx
    echo "<h1>$(hostname)</h1><p>Assets bucket: ${var.bucket_name}</p>" > /var/www/html/index.html
    systemctl enable --now nginx
  EOT

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_health_check" "web" {
  name = "${var.name_prefix}-web-hc"

  http_health_check {
    port = 80
  }
}

resource "google_compute_instance_group_manager" "web" {
  name               = "${var.name_prefix}-web-mig"
  base_instance_name = "${var.name_prefix}-web"
  zone               = var.zone
  target_size        = var.instance_count

  version {
    instance_template = google_compute_instance_template.web.id
  }

  named_port {
    name = "http"
    port = 80
  }

  auto_healing_policies {
    health_check      = google_compute_health_check.web.id
    initial_delay_sec = 120
  }
}
