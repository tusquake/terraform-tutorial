output "bucket_name" {
  description = "Paste this into the backend block of your main config."
  value       = google_storage_bucket.tfstate.name
}
