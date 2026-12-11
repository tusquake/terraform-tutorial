# ---------- 1. IMPLICIT dependency ----------
# "config" reads random_pet.name.id, so Terraform builds the pet first.
resource "random_pet" "name" {
  length = 2
}

resource "local_file" "config" {
  filename = "${path.module}/out/config.txt"
  content  = "app: ${random_pet.name.id}\nport: ${var.port}\n"
}

# ---------- 2. EXPLICIT dependency (a hidden, non-data ordering) ----------
# This file does not read anything from "config", but it must come after it.
resource "local_file" "after_config" {
  filename   = "${path.module}/out/after-config.txt"
  content    = "I am created after config.txt"
  depends_on = [local_file.config]
}

# ---------- 3. create_before_destroy ----------
# When app_version changes, the NEW file is made first, then the old one goes.
# terraform_data is used so the replace is easy to see in the plan.
resource "terraform_data" "service" {
  input = var.app_version

  # triggers_replace forces a REPLACE (not an in-place update) when the value changes.
  triggers_replace = [var.app_version]

  lifecycle {
    create_before_destroy = true
  }
}

# ---------- 4. ignore_changes ----------
# If someone edits "notes" outside Terraform, we do not fight them.
resource "terraform_data" "ignore_demo" {
  input = {
    owner = "platform"
    notes = "initial"
  }

  lifecycle {
    ignore_changes = [input]
  }
}

# ---------- 5. replace_triggered_by ----------
# "release" is rebuilt whenever "service" is replaced.
resource "terraform_data" "release" {
  input = "release"

  lifecycle {
    replace_triggered_by = [terraform_data.service]
  }
}

# ---------- 6. precondition and postcondition ----------
resource "local_file" "checked" {
  filename = "${path.module}/out/checked.txt"
  content  = "port is ${var.port}"

  lifecycle {
    # Runs BEFORE the resource is touched. Guards the inputs.
    precondition {
      condition     = var.port >= 1024 && var.port <= 65535
      error_message = "port must be between 1024 and 65535."
    }

    # Runs AFTER the resource is made. Guards the result.
    postcondition {
      condition     = self.content != ""
      error_message = "The file content must not be empty."
    }
  }
}

# ---------- 7. check block (a warning, not a blocker) ----------
# A failing check prints a warning but never stops the apply.
check "port_is_not_privileged" {
  assert {
    condition     = var.port > 1023
    error_message = "Ports below 1024 need root on most systems."
  }
}

# ---------- 8. prevent_destroy ----------
# A guard rail. Terraform refuses any plan that would destroy this.
resource "terraform_data" "precious" {
  count = var.protect_precious ? 1 : 0

  input = "do not delete me"

  lifecycle {
    prevent_destroy = true
  }
}
