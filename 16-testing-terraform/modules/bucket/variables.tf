variable "name" {
  description = "Globally unique bucket name."
  type        = string
}

variable "location" {
  description = "Bucket location, for example US-CENTRAL1."
  type        = string
  default     = "US-CENTRAL1"
}

variable "labels" {
  description = "Labels. The module requires an owner label."
  type        = map(string)

  validation {
    condition     = contains(keys(var.labels), "owner")
    error_message = "labels must include an owner."
  }
}

variable "versioning" {
  description = "Keep old object versions."
  type        = bool
  default     = true
}
