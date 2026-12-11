terraform {
  required_version = ">= 1.9"
}

# Read the producer's outputs. Here the producer uses a local backend.
# With GCS you would write:
#   backend = "gcs"
#   config  = { bucket = "...", prefix = "..." }
data "terraform_remote_state" "platform" {
  backend = "local"

  config = {
    path = "${path.module}/../terraform.tfstate"
  }
}

locals {
  contract = data.terraform_remote_state.platform.outputs.contract
}

resource "terraform_data" "app" {
  input = "app-on-${local.contract.platform_name}-in-${local.contract.region}"

  lifecycle {
    # Fail early and clearly if the producer made a breaking change.
    precondition {
      condition     = local.contract.contract_version == 1
      error_message = "Unsupported platform contract version. This stack expects version 1."
    }
  }
}

output "app_label" {
  value = terraform_data.app.output
}
