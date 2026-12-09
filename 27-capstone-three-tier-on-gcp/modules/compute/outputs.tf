output "instance_group" {
  description = "Instance group created by the manager."
  value       = google_compute_instance_group_manager.web.instance_group
}

output "service_account_email" {
  description = "Service account used by the VMs."
  value       = google_service_account.web.email
}
