terraform {
  required_version = ">= 1.9"

  required_providers {
    # Built-in provider that ships inside Terraform. No download.
    terraform = {
      source = "terraform.io/builtin/terraform"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# The default (un-aliased) configuration.
provider "local" {}

# A second configuration of the SAME provider, with an alias.
# local needs no settings, so this one is only for learning the plumbing.
# In real life the alias would carry a different region, project or identity.
provider "local" {
  alias = "secondary"
}
