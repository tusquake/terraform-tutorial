# Layer 2: platform. Changes monthly. Owned by the platform team.
# Real life: GKE cluster, shared load balancers, observability.

terraform {
  required_version = ">= 1.9.0"
}

variable "environment" {
  description = "dev, staging or prod."
  type        = string
  default     = "dev"
}

# Input that normally comes from the foundation layer (remote state or a data source).
variable "network_name" {
  description = "Network created by the foundation layer."
  type        = string
}

module "labels" {
  source      = "../../modules/standard_labels"
  team        = "platform"
  environment = var.environment
  layer       = "platform"
}

resource "terraform_data" "cluster" {
  input = {
    name    = "${module.labels.name_prefix}-cluster"
    network = var.network_name
    labels  = module.labels.labels
  }
}

output "cluster_name" {
  description = "Cluster name for the app layer."
  value       = terraform_data.cluster.output.name
}
