resource "google_storage_bucket" "this" {
  name     = var.name
  location = var.location
  labels   = var.labels

  # Safe by default. These are the module's contract, not options.
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = var.versioning
  }

  lifecycle {
    postcondition {
      condition     = self.uniform_bucket_level_access
      error_message = "Uniform bucket-level access must be on."
    }
  }
}
