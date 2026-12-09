output "workload_identity_provider" {
  description = "Paste this into the GitHub variable GCP_WIF_PROVIDER."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "service_account_email" {
  description = "Paste this into the GitHub variable GCP_SERVICE_ACCOUNT."
  value       = google_service_account.ci.email
}
