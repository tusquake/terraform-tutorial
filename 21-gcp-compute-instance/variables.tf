variable "project_id" {
  description = "Your GCP sandbox project ID (not the name, not the number)."
  type        = string
}

variable "region" {
  description = "Region for regional resources."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Zone for the VM. Must be inside the region."
  type        = string
  default     = "us-central1-a"
}

variable "machine_type" {
  description = "VM size. e2-micro is the smallest and cheapest."
  type        = string
  default     = "e2-micro"
}
