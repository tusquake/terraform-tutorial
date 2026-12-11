output "cluster_name" {
  description = "Cluster name, for gcloud container clusters get-credentials."
  value       = google_container_cluster.main.name
}

output "cluster_location" {
  description = "Zone or region of the cluster."
  value       = google_container_cluster.main.location
}

output "workload_service_account" {
  description = "Google service account that the Kubernetes service account may impersonate."
  value       = google_service_account.workload.email
}

output "get_credentials_command" {
  description = "Run this to point kubectl at the cluster."
  value       = "gcloud container clusters get-credentials ${google_container_cluster.main.name} --location ${google_container_cluster.main.location} --project ${var.project_id}"
}
