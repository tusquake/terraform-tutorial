locals {
  environment = "prod"

  # One place that defines the labels every resource must carry.
  common_labels = {
    app         = var.app
    environment = local.environment
    managed_by  = "terraform"
  }
}

module "network" {
  source = "../../modules/network"

  name_prefix = "${var.app}-${local.environment}"
  labels      = local.common_labels
}
