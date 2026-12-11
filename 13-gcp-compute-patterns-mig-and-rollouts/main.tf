locals {
  # Every version that should exist right now: "stable" always, "canary" only when asked for.
  versions = merge(
    { stable = var.stable_version },
    var.canary_version == null ? {} : { canary = var.canary_version },
  )

  name = "tf-mig"

  # Google's health-check and load balancer probes come from these ranges.
  google_probe_ranges = ["130.211.0.0/22", "35.191.0.0/16"]
}

resource "google_project_service" "compute" {
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

# --- Network (small, private, no external IPs) -------------------------
resource "google_compute_network" "main" {
  name                    = "${local.name}-vpc"
  auto_create_subnetworks = false

  depends_on = [google_project_service.compute]
}

resource "google_compute_subnetwork" "main" {
  name          = "${local.name}-subnet"
  region        = var.region
  network       = google_compute_network.main.id
  ip_cidr_range = "10.40.0.0/24"
}

resource "google_compute_firewall" "allow_probes" {
  name          = "${local.name}-allow-probes"
  network       = google_compute_network.main.name
  source_ranges = local.google_probe_ranges
  target_tags   = ["web"]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}

# --- Identity for the VMs ----------------------------------------------
resource "google_service_account" "web" {
  account_id   = "${local.name}-web"
  display_name = "Web VMs in the tutorial MIG"
}

# --- Instance templates (one per version) ------------------------------
# A template is IMMUTABLE. Changing it means a NEW template, so we use
# name_prefix and create_before_destroy: new one first, old one after.
resource "google_compute_instance_template" "web" {
  for_each = local.versions

  name_prefix  = "${local.name}-${each.key}-"
  machine_type = var.machine_type
  tags         = ["web"]

  labels = {
    app     = "tf-mig"
    version = each.value
  }

  disk {
    source_image = "debian-cloud/debian-12"
    auto_delete  = true
    boot         = true
    disk_size_gb = 10
  }

  network_interface {
    subnetwork = google_compute_subnetwork.main.id
    # No access_config block: no public IP. Only the load balancer can reach us.
  }

  service_account {
    email  = google_service_account.web.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    startup-script = <<-EOT
      #!/bin/bash
      mkdir -p /srv/www
      echo "hello from version ${each.value} on $(hostname)" > /srv/www/index.html
      systemd-run --unit=tiny-web python3 -m http.server 80 --directory /srv/www
    EOT
  }

  lifecycle {
    create_before_destroy = true
  }
}

# --- Health check -------------------------------------------------------
# One check feeds both the load balancer and auto-healing.
resource "google_compute_health_check" "web" {
  name                = "${local.name}-hc"
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = 80
    request_path = "/"
  }
}

# --- The regional managed instance group --------------------------------
resource "google_compute_region_instance_group_manager" "web" {
  name               = "${local.name}-mig"
  region             = var.region
  base_instance_name = local.name

  # The stable version fills whatever the canary does not take.
  version {
    name              = "stable"
    instance_template = google_compute_instance_template.web["stable"].self_link_unique
  }

  # The canary version only exists when canary_version is set.
  dynamic "version" {
    for_each = var.canary_version == null ? [] : [1]

    content {
      name              = "canary"
      instance_template = google_compute_instance_template.web["canary"].self_link_unique

      target_size {
        percent = var.canary_percent
      }
    }
  }

  named_port {
    name = "http"
    port = 80
  }

  auto_healing_policies {
    health_check      = google_compute_health_check.web.id
    initial_delay_sec = 120 # give the startup script time before judging health
  }

  update_policy {
    type                           = "PROACTIVE"
    minimal_action                 = "REPLACE"
    replacement_method             = "SUBSTITUTE"
    max_surge_fixed                = 3 # at least the number of zones for a regional MIG
    max_unavailable_fixed          = 0 # never drop below the target size
    instance_redistribution_type   = "PROACTIVE"
    most_disruptive_allowed_action = "REPLACE"
  }

  # No target_size here: the autoscaler owns the size.
}

resource "google_compute_region_autoscaler" "web" {
  name   = "${local.name}-autoscaler"
  region = var.region
  target = google_compute_region_instance_group_manager.web.id

  autoscaling_policy {
    min_replicas    = var.min_replicas
    max_replicas    = var.max_replicas
    cooldown_period = 90

    cpu_utilization {
      target = 0.6
    }
  }
}

# --- Global external HTTP load balancer ---------------------------------
resource "google_compute_backend_service" "web" {
  name                  = "${local.name}-backend"
  protocol              = "HTTP"
  port_name             = "http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  timeout_sec           = 10
  health_checks         = [google_compute_health_check.web.id]

  backend {
    group           = google_compute_region_instance_group_manager.web.instance_group
    balancing_mode  = "UTILIZATION"
    max_utilization = 0.8
    capacity_scaler = 1.0
  }
}

resource "google_compute_url_map" "web" {
  name            = "${local.name}-urlmap"
  default_service = google_compute_backend_service.web.id
}

resource "google_compute_target_http_proxy" "web" {
  name    = "${local.name}-proxy"
  url_map = google_compute_url_map.web.id
}

resource "google_compute_global_forwarding_rule" "web" {
  name                  = "${local.name}-fr"
  target                = google_compute_target_http_proxy.web.id
  port_range            = "80"
  load_balancing_scheme = "EXTERNAL_MANAGED"
}
