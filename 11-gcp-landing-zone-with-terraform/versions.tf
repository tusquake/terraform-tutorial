terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  # In real use this stack stores state in the bucket made by ./bootstrap.
  # It is left empty here so "init -backend=false" works for learning.
  # backend "gcs" {
  #   bucket = "REPLACE-with-bootstrap-output"
  #   prefix = "landing-zone/foundation"
  # }
}

# Impersonate the deployer service account when one is given.
provider "google" {
  region                      = var.region
  impersonate_service_account = var.deployer_sa_email == "" ? null : var.deployer_sa_email
}
