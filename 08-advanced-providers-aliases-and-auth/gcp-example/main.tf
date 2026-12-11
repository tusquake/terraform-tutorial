# READ-AND-VALIDATE EXAMPLE. Running it creates a small bucket pair (pennies).
# Pass values with -var, for example:
#   terraform plan -var project_id=my-sandbox -var deployer_sa_email=tf@my-sandbox.iam.gserviceaccount.com

# Default configuration: primary region. Short-lived credentials via
# impersonation (null means "do not impersonate").
provider "google" {
  project                     = var.project_id
  region                      = var.region
  impersonate_service_account = var.deployer_sa_email == "" ? null : var.deployer_sa_email
}

# Alias: same project, different region.
provider "google" {
  alias                       = "dr"
  project                     = var.project_id
  region                      = var.dr_region
  impersonate_service_account = var.deployer_sa_email == "" ? null : var.deployer_sa_email
}

# The beta provider is a separate plugin with the same credentials rules.
provider "google-beta" {
  project                     = var.project_id
  region                      = var.region
  impersonate_service_account = var.deployer_sa_email == "" ? null : var.deployer_sa_email
}

resource "google_storage_bucket" "primary" {
  name                        = "${var.project_id}-demo-primary"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true
}

resource "google_storage_bucket" "dr" {
  provider                    = google.dr
  name                        = "${var.project_id}-demo-dr"
  location                    = var.dr_region
  uniform_bucket_level_access = true
  force_destroy               = true
}

# Provider-defined function: pull a short name out of a full resource id.
output "primary_short_name" {
  value = provider::google::name_from_id(google_storage_bucket.primary.id)
}
