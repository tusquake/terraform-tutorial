terraform {
  required_version = ">= 1.9"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# The ROOT decides providers. The module only declares what it needs.
provider "local" {}

variable "services" {
  description = "Services to create. One module instance per entry."
  type = map(object({
    environment = string
    replicas    = optional(number, 1)
    ports = map(object({
      port     = number
      protocol = optional(string, "tcp")
      public   = optional(bool, false)
    }))
    resources = optional(object({
      cpu       = optional(number, 1)
      memory_mb = optional(number, 512)
    }), {})
  }))

  default = {
    web = {
      environment = "dev"
      ports = {
        http = { port = 8080, public = true }
      }
    }
    api = {
      environment = "prod"
      replicas    = 3
      ports = {
        grpc = { port = 9090 }
      }
      resources = { cpu = 2 }
    }
  }
}

# Composition: the root wires small modules together.
module "service" {
  source   = "./modules/service_config"
  for_each = var.services

  name        = each.key
  environment = each.value.environment
  replicas    = each.value.replicas
  ports       = each.value.ports
  resources   = each.value.resources
  out_dir     = "${path.root}/out"

  labels = {
    owner = "platform"
  }
}

output "summaries" {
  description = "One summary object per service."
  value       = { for name, m in module.service : name => m.summary }
}
