terraform {
  required_version = ">= 1.9"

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

# A random name. Picked once, then remembered in state.
resource "random_pet" "name" {
  length = 2
}

# One note file per entry. Keys are the addresses in state:
#   local_file.note["a"], local_file.note["b"]
resource "local_file" "note" {
  for_each = toset(["a", "b"])

  filename = "${path.module}/out/note-${each.key}.txt"
  content  = "note ${each.key} for ${random_pet.name.id}\n"
}

output "pet_name" {
  value = random_pet.name.id
}
