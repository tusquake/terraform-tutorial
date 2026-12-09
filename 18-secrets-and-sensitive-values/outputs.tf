output "db_user" {
  description = "Safe to show."
  value       = var.db_user
}

# Outputs that contain secrets MUST say sensitive = true,
# or Terraform refuses to continue.
output "db_password" {
  description = "Hidden in the terminal. Read it with: terraform output -raw db_password"
  value       = random_password.db.result
  sensitive   = true
}

output "credentials_file" {
  value = local_sensitive_file.db_credentials.filename
}
