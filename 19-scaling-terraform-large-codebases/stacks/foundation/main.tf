terraform {
  required_version = ">= 1.9.0"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Local backend so the lab is free. In real life this is a GCS backend with a
  # different prefix per stack (module 03).
  backend "local" {
    path = "../../.lab-state/foundation.tfstate"
  }
}

# The "slow" stack: changes a few times a year, many teams depend on it.
resource "random_pet" "network_name" {
  length    = 2
  separator = "-"
}

resource "terraform_data" "network" {
  input = {
    name = "net-${random_pet.network_name.id}"
    cidr = "10.20.0.0/16"
  }
}

# The outputs are this stack's public API. Consumers may only rely on these.
output "network" {
  description = "Contract for consumers: name and cidr of the shared network."
  value = {
    name = terraform_data.network.output.name
    cidr = terraform_data.network.output.cidr
  }
}
