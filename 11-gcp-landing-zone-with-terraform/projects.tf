# The project factory: one resource block, many projects.
resource "google_project" "this" {
  for_each = var.projects

  project_id      = local.project_ids[each.key]
  name            = local.project_ids[each.key]
  folder_id       = local.folder_ids[each.value.folder]
  billing_account = var.billing_account_id
  labels          = local.project_labels[each.key]

  # The default network is open and unmanaged. Never keep it.
  auto_create_network = false

  # Guard rail: a project cannot be deleted by "terraform destroy".
  # Change to "DELETE" deliberately when you really mean it.
  deletion_policy = "PREVENT"

  lifecycle {
    precondition {
      condition     = length(local.project_ids[each.key]) <= 30
      error_message = "Project id '${local.project_ids[each.key]}' is longer than 30 characters."
    }
  }
}

# Enable APIs. Always a for_each over a stable key.
resource "google_project_service" "this" {
  for_each = local.project_apis

  project = google_project.this[each.value.project].project_id
  service = each.value.api

  # Do not switch an API off when this resource is removed from code.
  disable_on_destroy = false
}
