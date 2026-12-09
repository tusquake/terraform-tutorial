variable "app_name" {
  description = "Name of the app. Used in file names."
  type        = string
  default     = "demo"
}

variable "replicas" {
  description = "How many copies of the config file to write."
  type        = number
  default     = 1

  validation {
    condition     = var.replicas >= 1 && var.replicas <= 5
    error_message = "replicas must be between 1 and 5."
  }
}

variable "debug" {
  description = "Turn on debug text in the file."
  type        = bool
  default     = false
}

variable "tags" {
  description = "A list of labels."
  type        = list(string)
  default     = ["learning"]
}

variable "settings" {
  description = "A map of key = value settings."
  type        = map(string)
  default = {
    color = "blue"
  }
}

variable "env" {
  description = "Environment name. No default, so Terraform will ask for it."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.env)
    error_message = "env must be dev, staging or prod."
  }
}
