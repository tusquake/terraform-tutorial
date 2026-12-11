# Three buckets for the policy exercise.
# "good" follows the rules. "bad_public" and "bad_region" each break some.
# You only PLAN this folder, you never apply it, so nothing is created.

resource "google_storage_bucket" "good" {
  name     = "${var.project_id}-good"
  location = "US-CENTRAL1"

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  labels = {
    owner       = "platform"
    cost_center = "cc-100"
  }
}

# Breaks: no uniform access, public access not enforced, no labels.
resource "google_storage_bucket" "bad_public" {
  name     = "${var.project_id}-bad-public"
  location = "US-CENTRAL1"

  uniform_bucket_level_access = false
  public_access_prevention    = "inherited"
}

# Breaks: a region outside the allowed list.
resource "google_storage_bucket" "bad_region" {
  name     = "${var.project_id}-bad-region"
  location = "ASIA-SOUTHEAST1"

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  labels = {
    owner       = "platform"
    cost_center = "cc-100"
  }
}

# A budget is a cost guardrail that lives in code. It only alerts, it never stops spending.
resource "google_billing_budget" "monthly" {
  count = var.billing_account_id == null ? 0 : 1

  billing_account = var.billing_account_id
  display_name    = "${var.project_id}-monthly"

  budget_filter {
    projects = ["projects/${var.project_number}"]
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = tostring(var.monthly_budget_usd)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
  }

  threshold_rules {
    threshold_percent = 0.9
  }

  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }
}
