variable "name_prefix" {
  description = "Prefix for every name, for example shop-dev."
  type        = string
}

variable "labels" {
  description = "Labels added to everything this module creates."
  type        = map(string)
  default     = {}
}
