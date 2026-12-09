terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "config" {
  count    = var.replicas
  filename = "${path.module}/out/${var.app_name}-${var.env}-${count.index}.txt"
  content = join("\n", [
    "app      = ${var.app_name}",
    "env      = ${var.env}",
    "debug    = ${var.debug}",
    "tags     = ${join(",", var.tags)}",
    "settings = ${jsonencode(var.settings)}",
    "",
  ])
}

output "files" {
  value = local_file.config[*].filename
}
