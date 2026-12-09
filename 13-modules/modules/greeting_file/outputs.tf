output "file_path" {
  description = "Where the file was written."
  value       = local_file.this.filename
}

output "text" {
  description = "The text inside the file."
  value       = local.text
}
