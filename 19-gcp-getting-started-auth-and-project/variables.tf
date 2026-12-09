variable "project_id" {
  description = "Your GCP sandbox project ID (not the name, not the number)."
  type        = string
}

variable "region" {
  description = "Region for regional resources."
  type        = string
  default     = "us-central1"
}
