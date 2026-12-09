terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

locals {
  raw_text = "${var.greeting}, ${var.who}!"
  text     = var.shout ? upper(local.raw_text) : local.raw_text
}

resource "local_file" "this" {
  filename = "${path.root}/out/${var.file_name}.txt"
  content  = "${local.text}\n"
}
