variable "app_name" {
  description = "Short name of the app. Used to build other names."
  type        = string
  default     = "shop"
}

variable "environment" {
  description = "Which environment this is (dev, test or prod)."
  type        = string
  default     = "dev"
}
