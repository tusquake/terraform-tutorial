# One-time bootstrap, run by a human. It lets GitHub Actions log in to GCP with NO stored key.
# Two identities: a planner that can only look, and an applier that can change things.

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "github-pool"
  display_name              = "GitHub Actions pool"
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-provider"
  display_name                       = "GitHub OIDC"

  # Copy facts from GitHub's signed token into attributes we can match on.
  attribute_mapping = {
    "google.subject"        = "assertion.sub"
    "attribute.repository"  = "assertion.repository"
    "attribute.environment" = "assertion.environment"
    "attribute.ref"         = "assertion.ref"
    "attribute.event_name"  = "assertion.event_name"
  }

  # Tokens from any other repository are rejected before any binding is checked.
  attribute_condition = "assertion.repository == \"${var.github_repo}\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

# --- Planner: read-only on the project, may use the state bucket ---------
resource "google_service_account" "planner" {
  account_id   = "tf-ci-planner"
  display_name = "Terraform plan from pull requests"
}

resource "google_service_account_iam_member" "planner_login" {
  service_account_id = google_service_account.planner.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repo}"
}

resource "google_project_iam_member" "planner_viewer" {
  project = var.project_id
  role    = "roles/viewer"
  member  = "serviceAccount:${google_service_account.planner.email}"
}

# --- Applier: only a job that runs inside the protected GitHub Environment can become this one ---
resource "google_service_account" "applier" {
  account_id   = "tf-ci-applier"
  display_name = "Terraform apply after merge"
}

resource "google_service_account_iam_member" "applier_login" {
  service_account_id = google_service_account.applier.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.environment/${var.apply_environment}"
}

# Sandbox only. A real applier gets a narrow, reviewed set of roles, not editor.
resource "google_project_iam_member" "applier_editor" {
  project = var.project_id
  role    = "roles/editor"
  member  = "serviceAccount:${google_service_account.applier.email}"
}

# --- State bucket access (the bucket already exists; this grants access only) ---
resource "google_storage_bucket_iam_member" "planner_state" {
  bucket = var.state_bucket
  role   = "roles/storage.objectUser" # read state AND write the lock object
  member = "serviceAccount:${google_service_account.planner.email}"
}

resource "google_storage_bucket_iam_member" "applier_state" {
  bucket = var.state_bucket
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.applier.email}"
}
