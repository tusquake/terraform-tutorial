# A "golden" module: tiny, boring, used everywhere. It is the single place that
# defines which labels every resource must carry.

terraform {
  required_version = ">= 1.9.0"
}

variable "team" {
  description = "Owning team, for example shop-team."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,30}$", var.team))
    error_message = "team must be lowercase letters, digits and dashes, 3 to 31 characters."
  }
}

variable "environment" {
  description = "One of dev, staging, prod."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

variable "layer" {
  description = "Which layer owns the resource: foundation, platform or app."
  type        = string

  validation {
    condition     = contains(["foundation", "platform", "app"], var.layer)
    error_message = "layer must be foundation, platform or app."
  }
}

output "labels" {
  description = "Labels to put on every resource. Keys and values are GCP-label safe."
  value = {
    team        = var.team
    environment = var.environment
    layer       = var.layer
    managed_by  = "terraform"
  }
}

output "name_prefix" {
  description = "Prefix for resource names, for example shop-team-prod."
  value       = "${var.team}-${var.environment}"
}
