variable "project_id" {
  description = "Your GCP sandbox project ID (not the name, not the number)."
  type        = string
}

variable "region" {
  description = "Region for the subnet, the MIG and the autoscaler."
  type        = string
  default     = "us-central1"
}

variable "machine_type" {
  description = "VM size for the web servers. e2-micro is the cheapest."
  type        = string
  default     = "e2-micro"
}

variable "stable_version" {
  description = "Label for the version that serves most traffic. It is baked into the web page."
  type        = string
  default     = "v1"
}

variable "canary_version" {
  description = "Label for a canary version. null means no canary."
  type        = string
  default     = null
}

variable "canary_percent" {
  description = "Share of the fleet that runs the canary version (1-50). Ignored when canary_version is null."
  type        = number
  default     = 25

  validation {
    condition     = var.canary_percent >= 1 && var.canary_percent <= 50
    error_message = "canary_percent must be between 1 and 50."
  }
}

variable "min_replicas" {
  description = "Autoscaler floor. A regional MIG spreads VMs over 3 zones, so 3 is the sensible minimum."
  type        = number
  default     = 3
}

variable "max_replicas" {
  description = "Autoscaler ceiling."
  type        = number
  default     = 4
}
