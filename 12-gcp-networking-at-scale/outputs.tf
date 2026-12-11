output "network_name" {
  value = google_compute_network.main.name
}

output "network_id" {
  description = "Full id. Downstream stacks use this as a contract."
  value       = google_compute_network.main.id
}

output "subnet_cidrs" {
  description = "Subnet name => CIDR range."
  value       = local.subnet_cidrs
}

output "subnet_ids" {
  description = "Subnet name => id. Consumers attach VMs and clusters to these."
  value       = { for k, s in google_compute_subnetwork.this : k => s.id }
}

output "psc_google_apis_ip" {
  value = google_compute_global_address.psc_apis.address
}
