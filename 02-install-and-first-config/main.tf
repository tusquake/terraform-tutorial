terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# A random, friendly name like "happy-otter".
resource "random_pet" "name" {
  length = 2
}

# A file whose name and content use the random name.
resource "local_file" "greeting" {
  filename = "${path.module}/greeting-${random_pet.name.id}.txt"
  content  = "Hello from Terraform, I am ${random_pet.name.id}!\n"
}

output "pet_name" {
  value = random_pet.name.id
}

output "file_path" {
  value = local_file.greeting.filename
}
