# READ-ONLY EXAMPLE: shows how the google provider is configured.
# You do not have to apply this. It is here so you can see the shape.
# The real GCP work starts in module 19.

terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

variable "project_id" {
  description = "Your GCP sandbox project id. Never hardcode it."
  type        = string
}

variable "region" {
  description = "Default region for resources."
  type        = string
  default     = "us-central1"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# A GCS bucket. Names are global, so we add the project id to make it unique.
resource "google_storage_bucket" "demo" {
  name                        = "${var.project_id}-tf-demo-bucket"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true
}
