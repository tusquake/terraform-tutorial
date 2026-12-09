terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# Use the same module twice with different inputs.
module "welcome" {
  source = "./modules/greeting_file"

  file_name = "welcome"
  greeting  = "Welcome"
  who       = "learner"
}

module "goodbye" {
  source = "./modules/greeting_file"

  file_name = "goodbye"
  greeting  = "Goodbye"
  who       = "learner"
  shout     = true
}

output "welcome_path" {
  value = module.welcome.file_path
}

output "goodbye_text" {
  value = module.goodbye.text
}
