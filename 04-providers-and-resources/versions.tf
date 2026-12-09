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

# Most providers need a "provider" block for settings.
# random and local need none, but here it is written out so you can see the shape.
provider "random" {}
provider "local" {}
