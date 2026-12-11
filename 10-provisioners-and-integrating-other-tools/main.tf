# ---------------------------------------------------------------
# 1. The "real" resource: Terraform owns its lifecycle.
# ---------------------------------------------------------------
resource "local_file" "greeting" {
  filename = "${path.module}/out/greeting.txt"
  content  = "hello from terraform\n"
}

# ---------------------------------------------------------------
# 2. A provisioner on terraform_data (the modern anchor, replaces null_resource).
#    Terraform does NOT know what the command does. It only knows
#    "exit code 0 = success". Nothing here is tracked in state.
# ---------------------------------------------------------------
resource "terraform_data" "say_hello" {
  input            = var.message
  triggers_replace = [var.message]

  # Runs once, right after CREATE.
  provisioner "local-exec" {
    command = "echo \"Created: $MSG\" >> ${path.module}/out/provisioner.log"

    # Pass data through the environment instead of splicing it into the
    # command text. This avoids shell-injection and quoting bugs.
    environment = {
      MSG = self.input
    }
  }

  # Runs just BEFORE destroy. Destroy-time provisioners may only use self.
  provisioner "local-exec" {
    when    = destroy
    command = "echo 'Destroying now' >> out/provisioner.log"
  }

  depends_on = [local_file.greeting]
}

# ---------------------------------------------------------------
# 3. on_failure = continue: the apply goes on even if the command fails.
#    Default is "fail": the resource is marked TAINTED and the apply stops.
# ---------------------------------------------------------------
resource "terraform_data" "best_effort" {
  provisioner "local-exec" {
    command    = "ls /this/path/does/not/exist"
    on_failure = continue
  }
}

# ---------------------------------------------------------------
# 4. The external data source: ask a program a question at PLAN time.
#    Contract: program reads JSON on stdin, prints ONE flat JSON object
#    of string values on stdout, exits 0.
# ---------------------------------------------------------------
data "external" "host_info" {
  program = ["sh", "${path.module}/scripts/host-info.sh"]

  query = {
    label = var.message
  }
}

# ---------------------------------------------------------------
# 5. Hand-off pattern: write a machine-readable file for another tool
#    (Ansible, a script, a CI step). Terraform tracks this file properly.
# ---------------------------------------------------------------
resource "local_file" "inventory" {
  filename = "${path.module}/out/inventory.json"
  content = jsonencode({
    schema_version = 1
    hosts = {
      web-1 = { address = "10.0.0.11", role = "web" }
      web-2 = { address = "10.0.0.12", role = "web" }
    }
    label = data.external.host_info.result.label_echo
  })
}
