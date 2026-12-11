# Layer 1: foundation. Changes rarely. Owned by the platform team.
# Real life: projects, org policies, state buckets, the shared network.

terraform {
  required_version = ">= 1.9.0"
}

variable "environment" {
  description = "dev, staging or prod."
  type        = string
  default     = "dev"
}

module "labels" {
  source      = "../../modules/standard_labels"
  team        = "platform"
  environment = var.environment
  layer       = "foundation"
}

module "network" {
  source      = "../../modules/network"
  name_prefix = module.labels.name_prefix
  cidr        = "10.0.0.0/16"
  labels      = module.labels.labels
}

# Outputs are the contract that the next layer reads.
output "network_name" {
  description = "Shared network name for the platform layer."
  value       = module.network.network_name
}
