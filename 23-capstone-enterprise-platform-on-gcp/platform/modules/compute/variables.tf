variable "name_prefix" {
  description = "Prefix for every name."
  type        = string
}

variable "zone" {
  description = "Zone for the instance group."
  type        = string
}

variable "machine_type" {
  description = "VM size."
  type        = string
}

variable "instance_count" {
  description = "Number of VMs."
  type        = number
}

variable "network_id" {
  description = "VPC id."
  type        = string
}

variable "subnet_id" {
  description = "Subnet id."
  type        = string
}

variable "network_tag" {
  description = "Network tag the firewall rules target."
  type        = string
}

variable "bucket_name" {
  description = "Bucket the VMs read from (shown on the web page)."
  type        = string
}

variable "labels" {
  description = "Labels for the VMs."
  type        = map(string)
  default     = {}
}
