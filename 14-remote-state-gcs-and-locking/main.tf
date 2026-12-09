terraform {
  required_version = ">= 1.5"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # To use remote state, copy backend.tf.example to backend.tf
  # and put your bucket name in it.
}

# A harmless resource so there is something to store in state.
resource "random_pet" "demo" {
  length = 2
}

output "pet" {
  value = random_pet.demo.id
}
