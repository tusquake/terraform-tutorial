output "load_balancer_ip" {
  description = "Public IP of the load balancer. curl http://THIS_IP/ after a few minutes."
  value       = google_compute_global_forwarding_rule.web.ip_address
}

output "template_names" {
  description = "The instance templates that currently exist, by version slot."
  value       = { for slot, t in google_compute_instance_template.web : slot => t.name }
}

output "mig_name" {
  description = "Name of the regional MIG, for gcloud commands."
  value       = google_compute_region_instance_group_manager.web.name
}
