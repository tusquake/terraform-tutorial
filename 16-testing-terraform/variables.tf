variable "app_name" {
  description = "Short name of the app. Lowercase letters, digits and dashes only."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,19}$", var.app_name))
    error_message = "app_name must be 3-20 characters, start with a letter, and use only a-z, 0-9 and dashes."
  }
}

variable "environment" {
  description = "Which environment this is."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "replicas" {
  description = "How many copies of the app should run. Written into the config file."
  type        = number
  default     = 1
}
