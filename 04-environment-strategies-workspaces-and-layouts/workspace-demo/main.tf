terraform {
  required_version = ">= 1.9"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

locals {
  # terraform.workspace is the name of the current workspace.
  env = terraform.workspace

  # Per-workspace settings. Unknown workspace names FAIL on purpose:
  # a typo should stop you, not silently get "small".
  settings = {
    default = { replicas = 1, size = "small" }
    dev     = { replicas = 1, size = "small" }
    prod    = { replicas = 3, size = "large" }
  }

  cfg = local.settings[local.env]
}

resource "local_file" "server" {
  count = local.cfg.replicas

  filename = "${path.module}/out/${local.env}-server-${count.index}.txt"
  content  = "env=${local.env} size=${local.cfg.size}\n"
}

output "workspace" {
  value = terraform.workspace
}

output "files" {
  value = local_file.server[*].filename
}
