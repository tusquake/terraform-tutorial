variable "create_extra" {
  description = "Set to true to create the optional extra file."
  type        = bool
  default     = false
}

variable "files" {
  description = "Map of file name to its text. One file is made per entry."
  type        = map(string)
  default = {
    "alpha.txt" = "I am alpha"
    "beta.txt"  = "I am beta"
    "gamma.txt" = "I am gamma"
  }
}

variable "bundle_parts" {
  description = "Parts to pack into one zip. Each becomes a source block."
  type = list(object({
    filename = string
    content  = string
  }))
  default = [
    { filename = "readme.txt", content = "Hello from the zip" },
    { filename = "config.txt", content = "mode=demo" },
  ]
}
