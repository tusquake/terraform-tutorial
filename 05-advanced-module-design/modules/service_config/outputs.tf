# Outputs are the module's public API. Keep them few and stable.

output "config_path" {
  description = "Where the generated config file was written."
  value       = local_file.config.filename
}

output "summary" {
  description = "Stable summary object for callers. Shape is part of the module contract."
  value = {
    name         = var.name
    environment  = var.environment
    replicas     = var.replicas
    public_ports = local.public_ports
    labels       = local.labels
  }

  precondition {
    condition     = length(local.public_ports) <= 2
    error_message = "A service may expose at most 2 public ports."
  }
}
