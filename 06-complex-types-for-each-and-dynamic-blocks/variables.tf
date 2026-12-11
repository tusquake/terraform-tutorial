variable "services" {
  description = "Services to render. The map KEY is the stable identity of each service."
  type = map(object({
    team     = string
    ports    = list(number)
    env_vars = optional(map(string), {})
  }))

  default = {
    web = {
      team  = "frontend"
      ports = [80, 443]
    }
    api = {
      team     = "backend"
      ports    = [8080]
      env_vars = { LOG_LEVEL = "info" }
    }
    worker = {
      team  = "backend"
      ports = []
    }
  }

  validation {
    condition     = alltrue([for name in keys(var.services) : can(regex("^[a-z][a-z0-9-]*$", name))])
    error_message = "Service keys must be lower case letters, digits and dashes, starting with a letter."
  }
}

variable "environments" {
  description = "Environments every service is deployed to."
  type        = set(string)
  default     = ["dev", "prod"]
}

variable "extra_json" {
  description = "Optional extra settings as a JSON string. Bad JSON falls back to defaults."
  type        = string
  default     = "{\"retries\": 3}"
}
