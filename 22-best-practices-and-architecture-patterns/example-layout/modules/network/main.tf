# Stand-in network module. A real one would create a VPC; this shows the shape:
# typed inputs in, one resource, outputs as a contract.

terraform {
  required_version = ">= 1.9.0"
}

variable "name_prefix" {
  description = "Prefix for every name."
  type        = string
}

variable "cidr" {
  description = "Network range."
  type        = string

  validation {
    condition     = can(cidrhost(var.cidr, 0))
    error_message = "cidr must be a valid CIDR block."
  }
}

variable "labels" {
  description = "Labels added to everything."
  type        = map(string)
  default     = {}
}

resource "terraform_data" "network" {
  input = {
    name   = "${var.name_prefix}-vpc"
    cidr   = var.cidr
    labels = var.labels
  }
}

output "network_name" {
  description = "Name of the network."
  value       = terraform_data.network.output.name
}
