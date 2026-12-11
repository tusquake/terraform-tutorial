output "deployment_keys" {
  description = "Stable keys of every service-in-environment file."
  value       = keys(local.deployments)
}

output "service_ports" {
  description = "Flattened (service, port) rows with their stable keys."
  value       = local.service_ports
}

output "services_by_team" {
  description = "Grouped with the ... operator."
  value       = local.services_by_team
}

output "notes" {
  description = "One note path per service, from a module with for_each."
  value       = { for name, m in module.note : name => m.path }
}

output "bundle_size_bytes" {
  value = data.archive_file.bundle.output_size
}
