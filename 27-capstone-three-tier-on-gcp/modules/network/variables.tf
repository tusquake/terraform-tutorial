variable "name_prefix" {
  description = "Prefix for every name, for example capstone-dev."
  type        = string
}

variable "region" {
  description = "Region for the subnet."
  type        = string
}

variable "web_cidr" {
  description = "CIDR allowed to reach port 80."
  type        = string
}

variable "subnet_cidr" {
  description = "IP range of the subnet."
  type        = string
  default     = "10.10.0.0/24"
}
