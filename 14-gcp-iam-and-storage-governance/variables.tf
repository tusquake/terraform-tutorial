variable "project_id" {
  description = "Your GCP sandbox project ID (not the name, not the number)."
  type        = string
}

variable "region" {
  description = "Bucket location and default region."
  type        = string
  default     = "us-central1"
}

variable "bucket_prefix" {
  description = "Bucket names are global. A random suffix is added to this prefix."
  type        = string
  default     = "tf-gov"
}

variable "retention_days" {
  description = "Objects in the governed bucket cannot be deleted for this many days. 0 turns the retention policy off. Keep 0 for a sandbox you plan to destroy: retained objects block deletion."
  type        = number
  default     = 0

  validation {
    condition     = var.retention_days >= 0 && var.retention_days <= 3650
    error_message = "retention_days must be between 0 and 3650."
  }
}

variable "kms_key_id" {
  description = "Full id of a Cloud KMS key for CMEK, or null to use Google-managed encryption."
  type        = string
  default     = null
}

variable "operators" {
  description = "Members (for example user:ana@example.com) allowed to impersonate the reader service account. Empty by default."
  type        = set(string)
  default     = []
}

variable "report_viewers" {
  description = "Members who may read only objects under reports/ in the governed bucket."
  type        = set(string)
  default     = []
}
