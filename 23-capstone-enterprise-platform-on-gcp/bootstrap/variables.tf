variable "project_id" {
  description = "Your GCP sandbox project id."
  type        = string
}

variable "region" {
  description = "Region for the state bucket."
  type        = string
  default     = "us-central1"
}
