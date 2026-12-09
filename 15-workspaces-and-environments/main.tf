terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "instance_count" {
  description = "How many 'servers' (files) to pretend to create."
  type        = number
  default     = 1
}

locals {
  # terraform.workspace is the name of the current workspace.
  env = terraform.workspace

  # Different sizes per workspace, with a safe fallback.
  sizes = {
    default = "small"
    dev     = "small"
    prod    = "large"
  }
  size = lookup(local.sizes, local.env, "small")
}

resource "local_file" "server" {
  count    = var.instance_count
  filename = "${path.module}/out/${local.env}-server-${count.index}.txt"
  content  = "env=${local.env} size=${local.size}\n"
}

output "workspace" {
  value = terraform.workspace
}

output "files" {
  value = local_file.server[*].filename
}
