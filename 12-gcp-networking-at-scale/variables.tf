variable "project_id" {
  description = "Host project that owns the network (a sandbox project). Never hardcode it."
  type        = string
}

variable "region" {
  description = "Region for regional resources."
  type        = string
  default     = "us-central1"
}

variable "name_prefix" {
  description = "Prefix for resource names."
  type        = string
  default     = "tfnet"
}

variable "supernet" {
  description = "The big block this VPC may use. All subnets are carved from it."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.supernet, 0))
    error_message = "supernet must be a valid CIDR block."
  }
}

variable "subnets" {
  description = "Subnet plan. newbits = how many bits to add to the supernet prefix. netnum = which block of that size. Never reuse or reorder numbers."
  type = map(object({
    newbits = number
    netnum  = number
  }))
  default = {
    app = { newbits = 8, netnum = 0 } # 10.20.0.0/24
    db  = { newbits = 8, netnum = 1 } # 10.20.1.0/24
    gke = { newbits = 6, netnum = 1 } # 10.20.4.0/22
  }
}

variable "service_project_ids" {
  description = "Projects that attach to this host project as Shared VPC service projects. Empty by default."
  type        = list(string)
  default     = []
}

variable "enable_shared_vpc_host" {
  description = "Turn the project into a Shared VPC host. Needs organization-level permission."
  type        = bool
  default     = false
}

variable "app_subnet_users" {
  description = "IAM members (for example group:team@example.com) allowed to use the app subnet from service projects."
  type        = list(string)
  default     = []
}
