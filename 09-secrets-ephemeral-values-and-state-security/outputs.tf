output "db_user" {
  description = "Safe to show."
  value       = var.db_user
}

# An output that carries a secret MUST be marked sensitive.
# Marking it hides it in the terminal. It is still in state.
output "stored_value" {
  description = "Hidden in the terminal. Read with: terraform output -raw stored_value"
  value       = random_password.stored.result
  sensitive   = true
}
