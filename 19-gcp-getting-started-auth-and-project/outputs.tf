output "project_number" {
  description = "The numeric ID of the project."
  value       = data.google_project.this.number
}

output "project_name" {
  value = data.google_project.this.name
}

output "zones_in_region" {
  description = "Zones available in the chosen region."
  value       = data.google_compute_zones.available.names
}
