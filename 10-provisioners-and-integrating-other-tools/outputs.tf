output "greeting_file" {
  description = "Path of the file Terraform created."
  value       = local_file.greeting.filename
}

# Outputs are the "API" of this stack. Other tools read them with:
#   terraform output -json inventory
# Keep them stable, documented and free of secrets.
output "inventory" {
  description = "Contract for downstream tools. schema_version changes on breaking changes."
  value = {
    schema_version = 1
    hosts = {
      web-1 = "10.0.0.11"
      web-2 = "10.0.0.12"
    }
  }
}

output "host_kernel" {
  description = "Answer from the external data source."
  value       = data.external.host_info.result.kernel
}
