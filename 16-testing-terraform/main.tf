locals {
  # The one naming rule for everything in this config.
  resource_name = "${var.app_name}-${var.environment}"
}

resource "local_file" "config" {
  filename = "${path.module}/out/${local.resource_name}.txt"
  content  = "app=${var.app_name}\nenv=${var.environment}\nreplicas=${var.replicas}\n"

  lifecycle {
    # A business rule that a variable validation cannot express (it needs TWO inputs).
    precondition {
      condition     = !(var.environment == "prod" && var.replicas < 2)
      error_message = "prod must run at least 2 replicas."
    }
  }
}

# A check block warns but never blocks. Good for "this smells wrong" rules.
check "dev_is_small" {
  assert {
    condition     = !(var.environment == "dev" && var.replicas > 3)
    error_message = "dev with more than 3 replicas is probably a mistake (cost)."
  }
}
