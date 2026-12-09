output "network_name" {
  value = google_compute_network.main.name
}

output "subnet_cidrs" {
  description = "Subnet name mapped to its IP range."
  value = {
    (google_compute_subnetwork.app.name) = google_compute_subnetwork.app.ip_cidr_range
    (google_compute_subnetwork.db.name)  = google_compute_subnetwork.db.ip_cidr_range
  }
}

output "firewall_rules" {
  value = [
    google_compute_firewall.allow_internal.name,
    google_compute_firewall.allow_iap_ssh.name,
    google_compute_firewall.allow_web.name,
  ]
}
