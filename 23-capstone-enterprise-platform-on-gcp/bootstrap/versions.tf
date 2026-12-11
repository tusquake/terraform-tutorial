terraform {
  required_version = ">= 1.9.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Bootstrap uses LOCAL state on purpose: the bucket that will hold remote state
  # does not exist yet. After the bucket exists you may migrate this state into it.
}

provider "google" {
  project = var.project_id
  region  = var.region
}
