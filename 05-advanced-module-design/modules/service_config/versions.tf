terraform {
  required_version = ">= 1.9"

  # Modules declare WHICH providers they need and a version RANGE.
  # They never contain a "provider" block: the caller configures providers.
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = ">= 2.5, < 3.0"
    }
  }
}
