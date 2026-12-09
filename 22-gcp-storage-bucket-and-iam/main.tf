provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "storage" {
  service            = "storage.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "iam" {
  service            = "iam.googleapis.com"
  disable_on_destroy = false
}

# Bucket names are unique across ALL of Google Cloud.
# A random suffix makes ours unique.
resource "random_id" "suffix" {
  byte_length = 3
}

resource "google_storage_bucket" "data" {
  name          = "${var.bucket_prefix}-${var.project_id}-${random_id.suffix.hex}"
  location      = var.region
  storage_class = "STANDARD"

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Lets "terraform destroy" delete the bucket even if it holds files.
  # Fine for learning. Think twice for real data.
  force_destroy = true

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      age = 30
    }
    action {
      type = "Delete"
    }
  }

  labels = {
    purpose = "terraform-learning"
  }

  depends_on = [google_project_service.storage]
}

# A service account that will be allowed to read the bucket.
resource "google_service_account" "reader" {
  account_id   = "tf-bucket-reader"
  display_name = "Reads the tutorial bucket"

  depends_on = [google_project_service.iam]
}

# IAM "member" = add ONE grant. It never removes other people's grants.
resource "google_storage_bucket_iam_member" "reader" {
  bucket = google_storage_bucket.data.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.reader.email}"
}

# Upload a small file so there is something to see.
resource "google_storage_bucket_object" "hello" {
  name    = "hello.txt"
  bucket  = google_storage_bucket.data.name
  content = "hello from terraform"
}
