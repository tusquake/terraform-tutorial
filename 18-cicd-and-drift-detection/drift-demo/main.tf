# A tiny, free, local config to practise the CI exit codes and saved plans.
terraform {
  required_version = ">= 1.9"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "app" {
  filename = "${path.module}/app.txt"
  content  = "version=1\n"
}
