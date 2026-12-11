# BOOTSTRAP: the chicken-and-egg step.
# Terraform needs a bucket for state and an identity to run as, but those
# must exist BEFORE Terraform can use them. So this tiny stack is applied
# ONCE by a human, with local state. Everything after it runs in CI.

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

variable "project_id" {
  description = "Seed project that holds state and the deployer identity. Create it by hand once."
  type        = string
}

variable "org_id" {
  description = "Numeric organization id."
  type        = string
}

variable "billing_account_id" {
  description = "Billing account id (XXXXXX-XXXXXX-XXXXXX)."
  type        = string
}

variable "region" {
  type    = string
  default = "us-central1"
}

variable "github_repository" {
  description = "GitHub repository allowed to deploy, as owner/name."
  type        = string
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# APIs the seed project needs.
resource "google_project_service" "seed" {
  for_each = toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "storage.googleapis.com",
  ])

  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

# 1. The state bucket.
resource "google_storage_bucket" "state" {
  name                        = "${var.project_id}-tfstate"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Protects against a bad write: you can restore an older version.
  versioning {
    enabled = true
  }

  # Keep history, but not forever (old versions may contain old secrets).
  lifecycle_rule {
    condition {
      num_newer_versions = 30
    }
    action {
      type = "Delete"
    }
  }

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [google_project_service.seed]
}

# 2. The identity Terraform runs as.
resource "google_service_account" "deployer" {
  project      = var.project_id
  account_id   = "tf-deployer"
  display_name = "Terraform deployer"

  depends_on = [google_project_service.seed]
}

# It may read and write state, and nothing else in this project.
resource "google_storage_bucket_iam_member" "deployer_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.deployer.email}"
}

# 3. Roles at the organization level, so it can build the landing zone.
#    These are the powerful part. Review them with care.
resource "google_organization_iam_member" "deployer" {
  for_each = toset([
    "roles/resourcemanager.folderAdmin",
    "roles/resourcemanager.projectCreator",
    "roles/orgpolicy.policyAdmin",
    "roles/logging.configWriter",
  ])

  org_id = var.org_id
  role   = each.key
  member = "serviceAccount:${google_service_account.deployer.email}"
}

resource "google_billing_account_iam_member" "deployer" {
  billing_account_id = var.billing_account_id
  role               = "roles/billing.user"
  member             = "serviceAccount:${google_service_account.deployer.email}"
}

# 4. Workload Identity Federation: GitHub Actions can become the deployer
#    without any key file.
resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = "github"

  depends_on = [google_project_service.seed]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-oidc"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
  }

  # Only tokens from OUR repository are accepted at all.
  attribute_condition = "assertion.repository == \"${var.github_repository}\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

# Allow that repository to impersonate the deployer.
resource "google_service_account_iam_member" "wif" {
  service_account_id = google_service_account.deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}

output "state_bucket" {
  value = google_storage_bucket.state.name
}

output "deployer_sa_email" {
  value = google_service_account.deployer.email
}

output "wif_provider" {
  description = "Value for the GitHub auth action: workload_identity_provider."
  value       = google_iam_workload_identity_pool_provider.github.name
}
