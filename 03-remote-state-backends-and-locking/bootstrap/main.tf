terraform {
  required_version = ">= 1.9"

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

# The bucket that holds Terraform state files.
resource "google_storage_bucket" "tfstate" {
  name     = var.bucket_name
  location = var.region

  # Keep old versions of every state object, so you can roll back.
  versioning {
    enabled = true
  }

  # Do not let old versions pile up forever, but keep a useful history.
  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      num_newer_versions = var.noncurrent_versions_to_keep
      with_state         = "ARCHIVED"
    }
  }

  # A deleted object can be recovered for 7 days.
  soft_delete_policy {
    retention_duration_seconds = 604800
  }

  # Permissions only at bucket level, never public.
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Optional customer-managed encryption key.
  dynamic "encryption" {
    for_each = var.kms_key_name == null ? [] : [var.kms_key_name]
    content {
      default_kms_key_name = encryption.value
    }
  }

  labels = {
    purpose = "terraform-state"
  }

  # Tutorial only. In real life: false.
  force_destroy = var.force_destroy
}

# Who may read and write state. Least privilege: objectUser can create,
# read, update and delete objects, which is what locking and state need.
resource "google_storage_bucket_iam_member" "writers" {
  for_each = var.state_writers

  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectUser"
  member = each.value
}
