# Boolean constraints: "enforce = TRUE" turns the rule on.
locals {
  enforced_constraints = toset([
    "iam.disableServiceAccountKeyCreation", # no JSON keys
    "compute.requireOsLogin",               # SSH through IAM, not metadata keys
    "storage.uniformBucketLevelAccess",     # no per-object ACLs
    "compute.skipDefaultNetworkCreation",   # no default VPC in new projects
    "sql.restrictPublicIp",                 # no public Cloud SQL
  ])
}

resource "google_org_policy_policy" "enforced" {
  for_each = local.enforced_constraints

  name   = "${local.org_parent}/policies/${each.key}"
  parent = local.org_parent

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# List constraint: only these locations are allowed for new resources.
resource "google_org_policy_policy" "locations" {
  name   = "${local.org_parent}/policies/gcp.resourceLocations"
  parent = local.org_parent

  spec {
    rules {
      values {
        allowed_values = var.allowed_locations
      }
    }
  }
}
