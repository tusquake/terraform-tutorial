variable "db_user" {
  description = "A normal, non-secret value."
  type        = string
  default     = "app_user"
}

variable "api_token" {
  description = "Demo secret. In real life supply it with the TF_VAR_api_token environment variable."
  type        = string
  sensitive   = true
  default     = "demo-not-a-real-token"
}

variable "rotation_version" {
  description = "Bump to re-run the provisioner that uses the ephemeral value."
  type        = number
  default     = 1
}
