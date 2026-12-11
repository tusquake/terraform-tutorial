# A central, locked-down log bucket inside the "logging" project.
resource "google_logging_project_bucket_config" "audit" {
  project        = google_project.this["logging"].project_id
  location       = "global"
  bucket_id      = "org-audit"
  retention_days = 400

  depends_on = [google_project_service.this]
}

# Organization-wide sink: audit logs from every project go to the bucket.
resource "google_logging_organization_sink" "audit" {
  name             = "org-audit-to-central"
  org_id           = var.org_id
  include_children = true

  destination = "logging.googleapis.com/${google_logging_project_bucket_config.audit.id}"

  filter = "logName:\"cloudaudit.googleapis.com\""
}

# The sink has its own identity. It must be allowed to write to the bucket.
resource "google_project_iam_member" "sink_writer" {
  project = google_project.this["logging"].project_id
  role    = "roles/logging.bucketWriter"
  member  = google_logging_organization_sink.audit.writer_identity
}
