variable "project_id" {
  description = "Your GCP sandbox project ID (not the name, not the number)."
  type        = string
}

variable "region" {
  description = "Region for regional resources."
  type        = string
  default     = "us-central1"
}

variable "bucket_prefix" {
  description = "Bucket names are global. We add a random suffix to this prefix."
  type        = string
  default     = "tf-learning"
}
