output "bucket_name" {
  value = google_storage_bucket.data.name
}

output "bucket_url" {
  value = google_storage_bucket.data.url
}

output "reader_service_account" {
  value = google_service_account.reader.email
}
