variable "bucket_name" {
  description = "Globally unique bucket name."
  type        = string
}

variable "region" {
  description = "Bucket location."
  type        = string
}

variable "labels" {
  description = "Labels for the bucket."
  type        = map(string)
  default     = {}
}
