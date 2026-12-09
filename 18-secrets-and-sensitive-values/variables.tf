variable "db_user" {
  description = "A normal, non-secret value."
  type        = string
  default     = "app_user"
}

variable "api_token" {
  description = "A secret value. Supply it with TF_VAR_api_token, never in a committed file."
  type        = string
  sensitive   = true
  default     = "demo-not-a-real-token"
}
