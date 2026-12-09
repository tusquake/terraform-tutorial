output "network_id" {
  description = "Id of the VPC."
  value       = google_compute_network.main.id
}

output "network_name" {
  description = "Name of the VPC."
  value       = google_compute_network.main.name
}

output "subnet_id" {
  description = "Id of the subnet."
  value       = google_compute_subnetwork.main.id
}

output "web_tag" {
  description = "Network tag that the firewall rules target."
  value       = local.web_tag
}
