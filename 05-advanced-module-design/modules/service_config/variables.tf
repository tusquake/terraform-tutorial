variable "name" {
  description = "Service name. Lower case letters, digits and dashes, 3 to 30 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,29}$", var.name))
    error_message = "name must start with a letter and use only a-z, 0-9 and dashes (3 to 30 characters)."
  }
}

variable "environment" {
  description = "Environment name."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "ports" {
  description = "Ports the service exposes, keyed by a short name. protocol defaults to tcp, public defaults to false."
  type = map(object({
    port     = number
    protocol = optional(string, "tcp")
    public   = optional(bool, false)
  }))

  validation {
    condition     = alltrue([for p in values(var.ports) : p.port >= 1 && p.port <= 65535])
    error_message = "Every port number must be between 1 and 65535."
  }

  validation {
    condition     = alltrue([for p in values(var.ports) : contains(["tcp", "udp"], p.protocol)])
    error_message = "protocol must be tcp or udp."
  }
}

variable "resources" {
  description = "CPU and memory. Both optional, with defaults."
  type = object({
    cpu       = optional(number, 1)
    memory_mb = optional(number, 512)
  })
  default  = {}
  nullable = false
}

variable "replicas" {
  description = "How many copies run. Production needs at least 2."
  type        = number
  default     = 1

  validation {
    condition     = var.replicas >= 1
    error_message = "replicas must be at least 1."
  }

  # This rule reads ANOTHER variable. Allowed since Terraform 1.9.
  validation {
    condition     = var.environment != "prod" || var.replicas >= 2
    error_message = "In prod, replicas must be at least 2."
  }
}

variable "labels" {
  description = "Extra labels. The module adds service and environment itself."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "out_dir" {
  description = "Folder where the generated config file is written."
  type        = string
}
