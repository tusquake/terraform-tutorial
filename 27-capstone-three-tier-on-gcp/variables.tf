variable "project_id" {
  description = "Your GCP sandbox project id."
  type        = string
}

variable "region" {
  description = "Region for the network and bucket."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Zone for the instance group."
  type        = string
  default     = "us-central1-a"
}

variable "app" {
  description = "Short app name used in every resource name."
  type        = string
  default     = "capstone"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"
}

variable "web_cidr" {
  description = "Who may reach port 80. Use your own public IP as x.x.x.x/32. Do not leave it open to the world."
  type        = string

  validation {
    condition     = can(cidrhost(var.web_cidr, 0))
    error_message = "web_cidr must be a valid CIDR block such as 203.0.113.5/32."
  }
}

variable "instance_count" {
  description = "How many web VMs to run."
  type        = number
  default     = 2

  validation {
    condition     = var.instance_count >= 1 && var.instance_count <= 3
    error_message = "Keep instance_count between 1 and 3 in this sandbox."
  }
}

variable "machine_type" {
  description = "VM size. e2-micro is the cheapest."
  type        = string
  default     = "e2-micro"
}
