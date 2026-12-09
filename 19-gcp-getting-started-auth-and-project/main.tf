provider "google" {
  project = var.project_id
  region  = var.region
}

# Read-only lookup of the project you are working in.
data "google_project" "this" {
  project_id = var.project_id
}

# Turn on an API (a service) in the project.
# Many resources fail with "API has not been used" until this is on.
resource "google_project_service" "compute" {
  project = var.project_id
  service = "compute.googleapis.com"

  # Do NOT switch the API off when we run terraform destroy.
  disable_on_destroy = false
}

# Read-only list of zones in the region.
data "google_compute_zones" "available" {
  project    = var.project_id
  region     = var.region
  depends_on = [google_project_service.compute]
}
