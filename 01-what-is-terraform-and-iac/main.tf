# A tiny "taste of IaC" example. It only writes a local file, so it is free and safe.
terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "taste" {
  filename = "${path.module}/hello-iac.txt"
  content  = "I was created by code, not by clicking.\n"
}
