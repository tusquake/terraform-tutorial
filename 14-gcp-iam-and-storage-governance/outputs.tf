output "governed_bucket" {
  description = "The bucket with retention, versioning and additive IAM."
  value       = google_storage_bucket.governed.name
}

output "authoritative_bucket" {
  description = "The bucket whose objectViewer role is managed authoritatively."
  value       = google_storage_bucket.authoritative.name
}

output "reader_service_account" {
  description = "Service account that reads both buckets."
  value       = google_service_account.reader.email
}

output "custom_role_id" {
  description = "Full id of the custom role."
  value       = google_project_iam_custom_role.object_writer.id
}
