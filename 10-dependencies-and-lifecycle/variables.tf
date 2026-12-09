variable "app_version" {
  description = "Version label. Changing it replaces the release marker."
  type        = string
  default     = "1.0.0"
}

variable "port" {
  description = "Port number. Must be between 1024 and 65535."
  type        = number
  default     = 8080
}
