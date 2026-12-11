variable "org_id" {
  description = "Numeric organization id (digits only). Find it with: gcloud organizations list"
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id must be digits only."
  }
}

variable "billing_account_id" {
  description = "Billing account id in the form XXXXXX-XXXXXX-XXXXXX."
  type        = string
}

variable "org_prefix" {
  description = "Short company prefix used in project ids (2 to 6 lowercase letters)."
  type        = string
  default     = "acme"

  validation {
    condition     = can(regex("^[a-z]{2,6}$", var.org_prefix))
    error_message = "org_prefix must be 2 to 6 lowercase letters."
  }
}

variable "region" {
  description = "Default region."
  type        = string
  default     = "us-central1"
}

variable "deployer_sa_email" {
  description = "Service account to impersonate. Empty means use your own credentials."
  type        = string
  default     = ""
}

variable "folders" {
  description = "Folder tree: name => parent name. A null parent means the folder sits directly under the organization. Only two levels are supported in this example."
  type        = map(string)
  default = {
    platform = null
    prod     = null
    nonprod  = null
  }
}

variable "projects" {
  description = "Project factory input. Key is the workload name."
  type = map(object({
    folder = string
    env    = string
    apis   = optional(list(string), [])
    labels = optional(map(string), {})
  }))
  default = {
    logging = {
      folder = "platform"
      env    = "shared"
      apis   = ["logging.googleapis.com"]
    }
    web-dev = {
      folder = "nonprod"
      env    = "dev"
      apis   = ["compute.googleapis.com"]
    }
    web-prod = {
      folder = "prod"
      env    = "prod"
      apis   = ["compute.googleapis.com", "container.googleapis.com"]
      labels = { data-class = "internal" }
    }
  }
}

variable "allowed_locations" {
  description = "Value groups allowed for resource locations (org policy)."
  type        = list(string)
  default     = ["in:us-locations"]
}
