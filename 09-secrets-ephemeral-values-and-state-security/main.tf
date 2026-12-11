# ---------------------------------------------------------------
# PART 1: the leak. A generated value ends up in STATE as plain text.
# ---------------------------------------------------------------
resource "random_password" "stored" {
  length  = 20
  special = false
}

# local_sensitive_file hides content in the plan and sets file mode 0600.
# The value is STILL stored in state in clear text.
resource "local_sensitive_file" "stored_demo" {
  filename        = "${path.module}/out/stored-demo.txt"
  file_permission = "0600"
  content         = "user=${var.db_user}\nvalue=${random_password.stored.result}\n"
}

# ---------------------------------------------------------------
# PART 2: sensitive is only a display setting.
# ---------------------------------------------------------------
locals {
  # Sensitivity spreads: a string that mixes in a sensitive value is sensitive.
  header = "Bearer ${var.api_token}"
}

resource "local_file" "uses_token" {
  filename = "${path.module}/out/header-demo.txt"
  content  = local.header # hidden in plan, plaintext in state
}

# ---------------------------------------------------------------
# PART 3: ephemeral. Exists only during this run. Never saved.
# ---------------------------------------------------------------
ephemeral "random_password" "session" {
  length  = 24
  special = false
}

# Ephemeral values may flow into: provisioners, connection blocks,
# provider configuration, write-only attributes, other ephemeral things.
# Here a provisioner uses it. The value is not written to plan or state.
resource "terraform_data" "uses_ephemeral" {
  # Changing this number re-runs the provisioner.
  input = var.rotation_version

  provisioner "local-exec" {
    command = "echo 'ephemeral value had length '$${#LEN}"
    environment = {
      LEN = ephemeral.random_password.session.result
    }
  }
}
