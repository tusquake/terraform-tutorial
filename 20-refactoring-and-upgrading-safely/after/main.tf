terraform {
  required_version = ">= 1.9.0"

  backend "local" {
    path = "../lab.tfstate"
  }
}

# The new layout: the web server moved into a module AND was renamed.
module "web" {
  source = "./modules/web"
  size   = "small"
}

# The databases were renamed from "db" to "databases".
resource "terraform_data" "databases" {
  for_each = toset(["orders", "users"])

  input = {
    role = "database"
    name = each.key
  }
}

# moved blocks tell Terraform "same thing, new address". No destroy, no create.
moved {
  from = terraform_data.web_server
  to   = module.web.terraform_data.server
}

moved {
  from = terraform_data.db
  to   = terraform_data.databases
}
