terraform {
  required_version = ">= 1.9"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # To use a remote backend, copy backend.tf.example to backend.tf and
  # follow the Readme. No backend block here means: local state file.
}

# ---- The PRODUCER stack -------------------------------------------------
# It owns some "platform" values and publishes them as outputs.

variable "hold_seconds" {
  description = "Make apply sleep this long so you can test locking from a second terminal."
  type        = number
  default     = 0
}

resource "random_pet" "platform" {
  length = 2
}

resource "terraform_data" "hold" {
  input = var.hold_seconds

  provisioner "local-exec" {
    command = "sleep ${var.hold_seconds}"
  }
}

# The outputs are the PUBLIC CONTRACT of this stack.
# Consumers may rely on these names and shapes, nothing else.
output "contract" {
  description = "Versioned contract for other stacks. Bump contract_version on breaking changes."
  value = {
    contract_version = 1
    platform_name    = random_pet.platform.id
    region           = "us-central1"
  }
}
