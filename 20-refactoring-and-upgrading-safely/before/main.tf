terraform {
  required_version = ">= 1.9.0"

  # Both "before" and "after" point at the SAME local state file on purpose.
  # That is how we rehearse a refactor without touching any cloud.
  backend "local" {
    path = "../lab.tfstate"
  }
}

# The old, flat layout: everything in the root, with a name we now dislike.
resource "terraform_data" "web_server" {
  input = {
    role = "web"
    size = "small"
  }
}

resource "terraform_data" "db" {
  for_each = toset(["orders", "users"])

  input = {
    role = "database"
    name = each.key
  }
}
