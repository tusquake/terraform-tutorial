terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"

      # This module ALSO expects the caller to hand over a second
      # configuration, which it will call "local.alt" internally.
      configuration_aliases = [local.alt]
    }
  }
}

# NOTE: there is no "provider" block in this module. Child modules should
# never configure providers. They only declare what they need.

variable "name" {
  type        = string
  description = "Used in the file names."
}

resource "local_file" "main" {
  filename = "${path.root}/out/writer-${var.name}-main.txt"
  content  = "main provider\n"
}

resource "local_file" "alt" {
  provider = local.alt
  filename = "${path.root}/out/writer-${var.name}-alt.txt"
  content  = "alt provider\n"
}
