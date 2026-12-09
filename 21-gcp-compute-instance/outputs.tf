output "instance_name" {
  value = google_compute_instance.vm.name
}

output "internal_ip" {
  value = google_compute_instance.vm.network_interface[0].network_ip
}

output "ssh_command" {
  description = "Copy and run this to log in through IAP."
  value       = "gcloud compute ssh ${google_compute_instance.vm.name} --zone ${var.zone} --tunnel-through-iap --project ${var.project_id}"
}
