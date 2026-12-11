locals {
  # Caller labels first, then ours. Ours win, so nobody can spoof them.
  labels = merge(var.labels, {
    service     = var.name
    environment = var.environment
  })

  public_ports = [for k, p in var.ports : k if p.public]

  config = {
    name      = var.name
    replicas  = var.replicas
    resources = var.resources
    ports     = var.ports
    labels    = local.labels
  }
}

resource "local_file" "config" {
  filename = "${var.out_dir}/${var.environment}-${var.name}.json"
  content  = jsonencode(local.config)

  lifecycle {
    precondition {
      condition     = length(var.ports) > 0
      error_message = "A service must expose at least one port."
    }
  }
}
