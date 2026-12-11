# Run from inside modules/bucket:  terraform init -backend=false && terraform test
# The mock provider replaces Google completely: no credentials, no network, no cost.

mock_provider "google" {
  # Computed values the real API would return. Without them, mocks make up random strings.
  mock_resource "google_storage_bucket" {
    defaults = {
      url = "gs://mock-bucket"
    }
  }
}

variables {
  name   = "demo-bucket-for-tests"
  labels = { owner = "platform" }
}

run "contract_is_safe_by_default" {
  command = apply

  assert {
    condition     = google_storage_bucket.this.uniform_bucket_level_access == true
    error_message = "Uniform access must be on."
  }

  assert {
    condition     = google_storage_bucket.this.public_access_prevention == "enforced"
    error_message = "Public access must be blocked."
  }

  assert {
    condition     = output.url == "gs://mock-bucket"
    error_message = "The url output should pass through the provider value."
  }
}

run "versioning_can_be_turned_off" {
  command = plan

  variables {
    versioning = false
  }

  assert {
    condition     = google_storage_bucket.this.versioning[0].enabled == false
    error_message = "versioning = false should reach the resource."
  }
}

run "owner_label_is_required" {
  command = plan

  variables {
    labels = { team = "x" }
  }

  expect_failures = [
    var.labels,
  ]
}
