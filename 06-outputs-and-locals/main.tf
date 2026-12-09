# A random pet name, like "gentle-otter". It is free and runs offline.
resource "random_pet" "suffix" {
  length = 2
}

# LOCALS: named values we compute once and reuse.
locals {
  # Build a name from other values.
  name_prefix = "${var.app_name}-${var.environment}"

  # Use a resource attribute inside a local.
  full_name = "${local.name_prefix}-${random_pet.suffix.id}"

  # A shared set of labels we can reuse everywhere.
  common_labels = {
    app         = var.app_name
    environment = var.environment
    managed_by  = "terraform"
  }
}

# A small text file written into this folder. It uses our locals.
resource "local_file" "info" {
  filename = "${path.module}/info.txt"
  content  = <<-EOT
    name: ${local.full_name}
    app: ${local.common_labels["app"]}
    environment: ${local.common_labels["environment"]}
  EOT
}

# A fake secret, so you can see how "sensitive" outputs behave.
resource "random_password" "db" {
  length  = 16
  special = false
}
