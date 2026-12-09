output "full_name" {
  description = "The generated name for our app."
  value       = local.full_name
}

output "labels" {
  description = "The shared labels map."
  value       = local.common_labels
}

output "info_file_path" {
  description = "Where the info file was written."
  value       = local_file.info.filename
}

output "db_password" {
  description = "A generated password. Hidden in normal output."
  value       = random_password.db.result
  sensitive   = true
}
