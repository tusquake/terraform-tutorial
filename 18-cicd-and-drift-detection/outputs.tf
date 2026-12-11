output "workload_identity_provider" {
  description = "Paste into the GitHub variable GCP_WIF_PROVIDER."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "planner_service_account" {
  description = "Paste into the GitHub variable GCP_PLANNER_SA."
  value       = google_service_account.planner.email
}

output "applier_service_account" {
  description = "Paste into the GitHub variable GCP_APPLIER_SA."
  value       = google_service_account.applier.email
}
