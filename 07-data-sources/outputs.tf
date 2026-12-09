output "team" {
  description = "Team name read from settings.json."
  value       = local.settings.team
}

output "replicas" {
  description = "Replica count read from settings.json."
  value       = local.settings.replicas
}

output "file_md5" {
  description = "A fingerprint of the file we read."
  value       = data.local_file.settings.content_md5
}
