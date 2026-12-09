# ---------- IMPLICIT dependency ----------
# "config" reads random_pet.name.id, so Terraform builds the pet first.
resource "random_pet" "name" {
  length = 2
}

resource "local_file" "config" {
  filename = "${path.module}/out/config.txt"
  content  = "app: ${random_pet.name.id}\nport: ${var.port}\n"
}

# ---------- EXPLICIT dependency ----------
# This file does not use anything from "config", but it must come after it.
resource "local_file" "after_config" {
  filename   = "${path.module}/out/after-config.txt"
  content    = "I am created after config.txt"
  depends_on = [local_file.config]
}

# ---------- lifecycle: create_before_destroy ----------
resource "local_file" "cbd" {
  filename = "${path.module}/out/cbd.txt"
  content  = "version ${var.app_version}"

  lifecycle {
    create_before_destroy = true
  }
}

# ---------- lifecycle: ignore_changes ----------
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

# ---------- lifecycle: replace_triggered_by ----------
# A marker that is rebuilt whenever app_version changes.
resource "terraform_data" "version_marker" {
  input = var.app_version
}

resource "terraform_data" "release" {
  input = "release"

  lifecycle {
    replace_triggered_by = [terraform_data.version_marker]
  }
}

# ---------- lifecycle: precondition and postcondition ----------
resource "local_file" "checked" {
  filename = "${path.module}/out/checked.txt"
  content  = "port is ${var.port}"

  lifecycle {
    precondition {
      condition     = var.port >= 1024 && var.port <= 65535
      error_message = "port must be between 1024 and 65535."
    }

    postcondition {
      condition     = self.content != ""
      error_message = "The file content must not be empty."
    }
  }
}

# ---------- lifecycle: prevent_destroy (shown, switched off) ----------
# Uncomment to see Terraform refuse to destroy this resource.
# resource "terraform_data" "precious" {
#   input = "do not delete me"
#
#   lifecycle {
#     prevent_destroy = true
#   }
# }
