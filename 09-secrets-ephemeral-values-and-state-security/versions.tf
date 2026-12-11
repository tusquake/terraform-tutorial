terraform {
  # Ephemeral resources need 1.10. Write-only attributes need 1.11.
  required_version = ">= 1.11"

  required_providers {
    random = {
      source = "hashicorp/random"
      # Ephemeral random_password arrived in 3.7.
      version = "~> 3.7"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
