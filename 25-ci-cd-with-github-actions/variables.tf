variable "project_id" {
  description = "Your GCP sandbox project id."
  type        = string
}

variable "region" {
  description = "Default region."
  type        = string
  default     = "us-central1"
}

variable "github_repo" {
  description = "The GitHub repository allowed to deploy, in the form owner/name."
  type        = string
}
