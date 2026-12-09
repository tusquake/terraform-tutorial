variable "project_id" {
  description = "Your GCP sandbox project ID."
  type        = string
}

variable "region" {
  description = "Where to create the bucket."
  type        = string
  default     = "us-central1"
}

variable "bucket_name" {
  description = "Globally unique bucket name, for example <project_id>-tfstate."
  type        = string
}
