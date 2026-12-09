variable "environment" {
  description = "dev, test or prod."
  type        = string
  default     = "dev"
}

variable "names" {
  description = "A list of people."
  type        = list(string)
  default     = ["asha", "bram", "chen", "dina"]
}

variable "ports" {
  description = "A map of service name to port."
  type        = map(number)
  default = {
    web = 80
    api = 8080
    db  = 5432
  }
}
