variable "project_id" {
  description = "Project that holds the CI identities and is managed by the pipeline."
  type        = string
}

variable "region" {
  description = "Default region."
  type        = string
  default     = "us-central1"
}

variable "github_repo" {
  description = "The only GitHub repository allowed to log in, as owner/name."
  type        = string
}

variable "state_bucket" {
  description = "Name of the existing GCS bucket that holds Terraform state."
  type        = string
}

variable "apply_environment" {
  description = "GitHub Environment name whose jobs may use the apply identity."
  type        = string
  default     = "production"
}
