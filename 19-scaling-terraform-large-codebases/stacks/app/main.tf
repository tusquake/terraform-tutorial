terraform {
  required_version = ">= 1.9.0"

  backend "local" {
    path = "../../.lab-state/app.tfstate"
  }
}

variable "app_name" {
  description = "Name of this app."
  type        = string
  default     = "shop"
}

# The "fast" stack: changes daily. It READS the foundation stack's outputs.
# Real life: backend = "gcs" with bucket and prefix; same idea.
data "terraform_remote_state" "foundation" {
  backend = "local"

  config = {
    path = "../../.lab-state/foundation.tfstate"
  }
}

locals {
  network = data.terraform_remote_state.foundation.outputs.network
}

resource "terraform_data" "app" {
  input = {
    name         = var.app_name
    attached_to  = local.network.name
    inside_range = local.network.cidr
  }
}

output "app" {
  description = "What the app stack built."
  value       = terraform_data.app.output
}
