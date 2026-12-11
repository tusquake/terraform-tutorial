resource "google_project_service" "storage" {
  service            = "storage.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "iam" {
  service            = "iam.googleapis.com"
  disable_on_destroy = false
}

resource "random_id" "suffix" {
  byte_length = 3
}

locals {
  labels = {
    purpose = "terraform-learning"
    owner   = "platform-team"
  }
}

# --- Identities -----------------------------------------------------------
resource "google_service_account" "reader" {
  account_id   = "tf-gov-reader"
  display_name = "Reads the governed bucket"

  depends_on = [google_project_service.iam]
}

resource "google_service_account" "writer" {
  account_id   = "tf-gov-writer"
  display_name = "Writes the governed bucket"

  depends_on = [google_project_service.iam]
}

# Who may act AS the reader. Additive: one grant per operator.
resource "google_service_account_iam_member" "operators_impersonate_reader" {
  for_each = var.operators

  service_account_id = google_service_account.reader.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = each.value
}

# --- Custom role: only what the writer really needs -----------------------
resource "google_project_iam_custom_role" "object_writer" {
  role_id     = "tfGovObjectWriter${random_id.suffix.hex}"
  title       = "Tutorial object writer"
  description = "Create objects and read their metadata. Cannot delete or overwrite."
  permissions = [
    "storage.objects.create",
    "storage.objects.get",
    "storage.objects.list",
  ]
}

# --- Bucket 1: the governed bucket ----------------------------------------
resource "google_storage_bucket" "governed" {
  name     = "${var.bucket_prefix}-gov-${random_id.suffix.hex}"
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  # Objects cannot be deleted or replaced before this age.
  # NOT locked on purpose: a locked policy can never be shortened or removed.
  dynamic "retention_policy" {
    for_each = var.retention_days > 0 ? [var.retention_days] : []

    content {
      retention_period = retention_policy.value * 86400
      is_locked        = false
    }
  }

  # Optional customer-managed encryption key.
  dynamic "encryption" {
    for_each = var.kms_key_id == null ? [] : [var.kms_key_id]

    content {
      default_kms_key_name = encryption.value
    }
  }

  lifecycle_rule {
    condition {
      age = 90
    }
    action {
      type          = "SetStorageClass"
      storage_class = "NEARLINE"
    }
  }

  lifecycle_rule {
    condition {
      days_since_noncurrent_time = 30
    }
    action {
      type = "Delete"
    }
  }

  # Test bucket: allow destroy even with objects. Do NOT copy this to real data.
  force_destroy = true

  labels = local.labels

  depends_on = [google_project_service.storage]
}

# ADDITIVE: adds one grant, ignores everyone else's grants on this bucket.
resource "google_storage_bucket_iam_member" "reader" {
  bucket = google_storage_bucket.governed.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.reader.email}"
}

# Custom role, granted additively to the writer.
resource "google_storage_bucket_iam_member" "writer" {
  bucket = google_storage_bucket.governed.name
  role   = google_project_iam_custom_role.object_writer.id
  member = "serviceAccount:${google_service_account.writer.email}"
}

# CONDITIONAL: report viewers can only read objects whose name starts with reports/.
resource "google_storage_bucket_iam_member" "report_viewers" {
  for_each = var.report_viewers

  bucket = google_storage_bucket.governed.name
  role   = "roles/storage.objectViewer"
  member = each.value

  condition {
    title       = "only-reports-prefix"
    description = "Read objects under reports/ only"
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.governed.name}/objects/reports/\")"
  }
}

# --- Bucket 2: authoritative IAM for ONE role -----------------------------
resource "google_storage_bucket" "authoritative" {
  name     = "${var.bucket_prefix}-auth-${random_id.suffix.hex}"
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true

  labels = local.labels

  depends_on = [google_project_service.storage]
}

# AUTHORITATIVE for this role on this bucket: Terraform becomes the ONLY source of
# who holds objectViewer here. Anyone added by hand will be removed at the next apply.
resource "google_storage_bucket_iam_binding" "viewers" {
  bucket = google_storage_bucket.authoritative.name
  role   = "roles/storage.objectViewer"
  members = [
    "serviceAccount:${google_service_account.reader.email}",
  ]
}

# A tiny object so there is something to read. It lives in the bucket WITHOUT a
# retention policy, so "terraform destroy" can always delete it.
resource "google_storage_bucket_object" "hello" {
  name    = "reports/hello.txt"
  bucket  = google_storage_bucket.authoritative.name
  content = "hello from terraform"
}
