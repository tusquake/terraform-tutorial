terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# The bucket that will hold Terraform state files.
resource "google_storage_bucket" "tfstate" {
  name     = var.bucket_name
  location = var.region

  # Keep every old version of the state file, so you can roll back.
  versioning {
    enabled = true
  }

  # Only use bucket-level permissions (simpler and safer).
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # For this tutorial we allow deleting a non-empty bucket on destroy.
  # In real life set this to false to protect your state history.
  force_destroy = true
}
