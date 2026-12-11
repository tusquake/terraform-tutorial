# Layer 3: app. Changes daily. Owned by the product team.
# Real life: Cloud Run services, databases, buckets, IAM for one app.

terraform {
  required_version = ">= 1.9.0"
}

variable "environment" {
  description = "dev, staging or prod."
  type        = string
  default     = "dev"
}

variable "cluster_name" {
  description = "Cluster created by the platform layer."
  type        = string
}

module "labels" {
  source      = "../../modules/standard_labels"
  team        = "shop-team"
  environment = var.environment
  layer       = "app"
}

resource "terraform_data" "shop" {
  input = {
    name    = "${module.labels.name_prefix}-shop"
    cluster = var.cluster_name
    labels  = module.labels.labels
  }
}

output "app_name" {
  description = "Name of the deployed app."
  value       = terraform_data.shop.output.name
}
