variable "app_version" {
  description = "Version label. Changing it replaces terraform_data.service."
  type        = string
  default     = "1.0.0"
}

variable "port" {
  description = "Port number. Must be between 1024 and 65535."
  type        = number
  default     = 8080
}

variable "protect_precious" {
  description = "Create a resource protected by prevent_destroy. Set to false to remove it from config."
  type        = bool
  default     = false
}
