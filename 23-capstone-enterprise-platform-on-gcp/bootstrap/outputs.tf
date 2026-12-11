output "state_bucket" {
  description = "Pass this to terraform init -backend-config=\"bucket=...\" in the platform folder."
  value       = google_storage_bucket.state.name
}

output "runner_service_account" {
  description = "Service account for the CI pipeline."
  value       = google_service_account.terraform.email
}
