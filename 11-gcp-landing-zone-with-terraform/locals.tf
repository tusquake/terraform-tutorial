locals {
  org_parent = "organizations/${var.org_id}"

  # Naming convention: <prefix>-<workload>  (project id must be <= 30 chars)
  project_ids = {
    for name, p in var.projects : name => "${var.org_prefix}-${name}"
  }

  # Every project gets these labels. Per-project labels are merged on top.
  base_labels = {
    managed-by = "terraform"
    org        = var.org_prefix
  }

  project_labels = {
    for name, p in var.projects : name => merge(
      local.base_labels,
      { env = p.env, workload = name },
      p.labels,
    )
  }

  # Flatten "project -> list of APIs" into one map with a stable key.
  # Key = "<project>/<api>". Adding an API never moves the others.
  project_apis = merge([
    for name, p in var.projects : {
      for api in p.apis : "${name}/${api}" => {
        project = name
        api     = api
      }
    }
  ]...)

  # Folders without a parent are created first, children second.
  top_folders   = { for name, parent in var.folders : name => parent if parent == null }
  child_folders = { for name, parent in var.folders : name => parent if parent != null }
}
