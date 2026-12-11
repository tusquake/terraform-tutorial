variable "project_id" {
  description = "Project that owns the resources. Never hardcode it."
  type        = string
}

variable "region" {
  description = "Primary region."
  type        = string
  default     = "us-central1"
}

variable "dr_region" {
  description = "Second region for the disaster recovery copy."
  type        = string
  default     = "us-east1"
}

variable "deployer_sa_email" {
  description = "Service account Terraform should impersonate. Empty means use your own credentials."
  type        = string
  default     = ""
}
