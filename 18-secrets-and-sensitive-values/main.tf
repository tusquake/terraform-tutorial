# Terraform makes a random password for us. Nobody ever types it.
resource "random_password" "db" {
  length           = 20
  special          = true
  override_special = "!#%*-_"
}

# Writes a file that contains a secret.
# local_sensitive_file hides the content in plan output and sets mode 0600.
resource "local_sensitive_file" "db_credentials" {
  filename        = "${path.module}/out/db_credentials.txt"
  file_permission = "0600"
  content         = "user=${var.db_user}\npassword=${random_password.db.result}\n"
}

# Using a sensitive variable inside a plain local value
# makes the local value sensitive too ("sensitivity spreads").
locals {
  auth_header = "Bearer ${var.api_token}"
}

resource "local_file" "uses_token" {
  filename = "${path.module}/out/auth.txt"
  # Content built from a sensitive value is hidden in plans automatically.
  content = local.auth_header
}
