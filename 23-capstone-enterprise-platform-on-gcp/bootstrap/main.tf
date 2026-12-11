# Step 1 of the capstone: the pieces every other stack depends on.

locals {
  apis = [
    "compute.googleapis.com",
    "iam.googleapis.com",
    "storage.googleapis.com",
    "cloudresourcemanager.googleapis.com",
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.apis)

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

resource "random_id" "suffix" {
  byte_length = 3
}

# Remote state bucket: versioned so a bad state write can be rolled back.
resource "google_storage_bucket" "state" {
  name                        = "${var.project_id}-tfstate-${random_id.suffix.hex}"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true # sandbox only

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 20
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [google_project_service.apis]
}

# The identity the CI pipeline runs as (see module 18 for Workload Identity Federation).
resource "google_service_account" "terraform" {
  account_id   = "capstone-terraform"
  display_name = "Capstone Terraform runner"

  depends_on = [google_project_service.apis]
}

# Additive grant on one bucket: the runner can read and write state, nothing else here.
resource "google_storage_bucket_iam_member" "state_rw" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.terraform.email}"
}
