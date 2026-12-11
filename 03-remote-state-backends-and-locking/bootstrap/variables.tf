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

variable "kms_key_name" {
  description = "Optional Cloud KMS key (full resource ID) to encrypt state objects with. Null means Google-managed encryption."
  type        = string
  default     = null
}

variable "state_writers" {
  description = "IAM members (for example serviceAccount:ci@PROJECT.iam.gserviceaccount.com) allowed to read and write state objects."
  type        = set(string)
  default     = []
}

variable "force_destroy" {
  description = "Allow destroying a non-empty bucket. True only for this tutorial. Keep false in real life."
  type        = bool
  default     = true
}

variable "noncurrent_versions_to_keep" {
  description = "How many old versions of each state object to keep."
  type        = number
  default     = 20
}
