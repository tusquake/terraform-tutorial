resource "google_project_service" "compute" {
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

# ---------------------------------------------------------------
# IP plan: carve every subnet out of ONE supernet with cidrsubnet().
# The numbers live in a variable, so the plan is reviewable and the
# addresses never move when someone adds a subnet.
# ---------------------------------------------------------------
locals {
  subnet_cidrs = {
    for name, s in var.subnets : name => cidrsubnet(var.supernet, s.newbits, s.netnum)
  }

  # Secondary ranges (pods/services for GKE) come from a different block, so
  # they never collide with VM addresses.
  gke_pods     = "10.64.0.0/16"
  gke_services = "10.65.0.0/20"
}

# ---------------------------------------------------------------
# The VPC (custom mode: we create every subnet ourselves).
# ---------------------------------------------------------------
resource "google_compute_network" "main" {
  name                    = "${var.name_prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "GLOBAL"

  depends_on = [google_project_service.compute]
}

resource "google_compute_subnetwork" "this" {
  for_each = local.subnet_cidrs

  name                     = "${var.name_prefix}-${each.key}"
  region                   = var.region
  network                  = google_compute_network.main.id
  ip_cidr_range            = each.value
  private_ip_google_access = true

  # Only the gke subnet gets secondary ranges.
  dynamic "secondary_ip_range" {
    for_each = each.key == "gke" ? {
      pods     = local.gke_pods
      services = local.gke_services
    } : {}

    content {
      range_name    = secondary_ip_range.key
      ip_cidr_range = secondary_ip_range.value
    }
  }

  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# ---------------------------------------------------------------
# Outbound internet without public IPs: Cloud Router + Cloud NAT.
# ---------------------------------------------------------------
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

# ---------------------------------------------------------------
# Firewall: a network firewall POLICY (not legacy per-VPC rules).
# Policies can be shared, ordered by priority, and (at org/folder
# level) inherited. This one is attached to the VPC.
# ---------------------------------------------------------------
resource "google_compute_network_firewall_policy" "main" {
  name        = "${var.name_prefix}-policy"
  description = "Baseline rules for the VPC"
}

resource "google_compute_network_firewall_policy_rule" "allow_internal" {
  firewall_policy = google_compute_network_firewall_policy.main.name
  rule_name       = "allow-internal"
  priority        = 1000
  direction       = "INGRESS"
  action          = "allow"

  match {
    src_ip_ranges = [var.supernet]

    layer4_configs {
      ip_protocol = "all"
    }
  }
}

resource "google_compute_network_firewall_policy_rule" "allow_iap_ssh" {
  firewall_policy = google_compute_network_firewall_policy.main.name
  rule_name       = "allow-iap-ssh"
  priority        = 1100
  direction       = "INGRESS"
  action          = "allow"
  enable_logging  = true

  match {
    src_ip_ranges = ["35.235.240.0/20"] # Google's IAP range

    layer4_configs {
      ip_protocol = "tcp"
      ports       = ["22"]
    }
  }
}

resource "google_compute_network_firewall_policy_rule" "deny_rest" {
  firewall_policy = google_compute_network_firewall_policy.main.name
  rule_name       = "deny-all-other-ingress"
  priority        = 65000
  direction       = "INGRESS"
  action          = "deny"
  enable_logging  = true

  match {
    src_ip_ranges = ["0.0.0.0/0"]

    layer4_configs {
      ip_protocol = "all"
    }
  }
}

resource "google_compute_network_firewall_policy_association" "main" {
  name              = "${var.name_prefix}-assoc"
  attachment_target = google_compute_network.main.id
  firewall_policy   = google_compute_network_firewall_policy.main.name
}

# ---------------------------------------------------------------
# Private Service Connect for Google APIs: a private IP inside our
# VPC that reaches Google APIs, with no internet and no public range.
# ---------------------------------------------------------------
resource "google_compute_global_address" "psc_apis" {
  name         = "${var.name_prefix}-psc-apis"
  purpose      = "PRIVATE_SERVICE_CONNECT"
  address_type = "INTERNAL"
  network      = google_compute_network.main.id
  address      = "10.30.0.5" # outside the supernet on purpose
}

resource "google_compute_global_forwarding_rule" "psc_apis" {
  # Name rules for PSC Google-API endpoints are strict: letters and digits only.
  name                  = "pscgoogleapis"
  network               = google_compute_network.main.id
  ip_address            = google_compute_global_address.psc_apis.id
  target                = "all-apis"
  load_balancing_scheme = ""
}

# ---------------------------------------------------------------
# Private DNS: names that resolve only inside the VPC.
# ---------------------------------------------------------------
resource "google_dns_managed_zone" "internal" {
  name       = "${var.name_prefix}-internal"
  dns_name   = "corp.internal."
  visibility = "private"

  private_visibility_config {
    networks {
      network_url = google_compute_network.main.id
    }
  }

  depends_on = [google_project_service.compute]
}

# ---------------------------------------------------------------
# Hub and spoke with VPC peering. Peering is NOT transitive:
# spoke A cannot reach spoke B through the hub.
# ---------------------------------------------------------------
resource "google_compute_network" "spoke" {
  name                    = "${var.name_prefix}-spoke"
  auto_create_subnetworks = false

  depends_on = [google_project_service.compute]
}

resource "google_compute_network_peering" "hub_to_spoke" {
  name         = "${var.name_prefix}-hub-to-spoke"
  network      = google_compute_network.main.self_link
  peer_network = google_compute_network.spoke.self_link
}

resource "google_compute_network_peering" "spoke_to_hub" {
  name         = "${var.name_prefix}-spoke-to-hub"
  network      = google_compute_network.spoke.self_link
  peer_network = google_compute_network.main.self_link
}

# ---------------------------------------------------------------
# Shared VPC: one host project owns the network, service projects use it.
# Off by default because it needs organization-level permission.
# ---------------------------------------------------------------
resource "google_compute_shared_vpc_host_project" "host" {
  count   = var.enable_shared_vpc_host ? 1 : 0
  project = var.project_id
}

resource "google_compute_shared_vpc_service_project" "service" {
  for_each = var.enable_shared_vpc_host ? toset(var.service_project_ids) : toset([])

  host_project    = google_compute_shared_vpc_host_project.host[0].project
  service_project = each.value
}

# Service projects may only use the subnets they are granted.
# Granting per subnet, not per project, keeps the blast radius small.
# Members look like "group:app-team@example.com" or "serviceAccount:...".
resource "google_compute_subnetwork_iam_member" "app_users" {
  for_each = var.enable_shared_vpc_host ? toset(var.app_subnet_users) : toset([])

  project    = var.project_id
  region     = var.region
  subnetwork = google_compute_subnetwork.this["app"].name
  role       = "roles/compute.networkUser"
  member     = each.value
}
