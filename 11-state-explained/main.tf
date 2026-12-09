terraform {
  required_version = ">= 1.5"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# A random two-word name. It is picked once and then remembered in state.
resource "random_pet" "name" {
  length = 2
}

# A small text file that uses the random name.
resource "local_file" "note" {
  filename = "${path.module}/note.txt"
  content  = "Hello from ${random_pet.name.id}\n"
}

output "pet_name" {
  value = random_pet.name.id
}
