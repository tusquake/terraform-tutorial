terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

locals {
  name   = "  My Cool App  "
  tags   = ["web", "api", "db"]
  prices = { apple = 3, pear = 5, plum = 4 }
  nums   = [5, 2, 9, 1]
  json   = "{\"port\": 8080, \"debug\": true}"
}

# Strings
output "string_functions" {
  value = {
    trimmed = trimspace(local.name)
    upper   = upper(trimspace(local.name))
    slug    = replace(lower(trimspace(local.name)), " ", "-")
    joined  = join(",", local.tags)
    split   = split(",", "a,b,c")
    format  = format("%s has %d tags", "app", length(local.tags))
  }
}

# Numbers
output "number_functions" {
  value = {
    biggest  = max(local.nums...)
    smallest = min(local.nums...)
    ceil     = ceil(4.2)
    floor    = floor(4.8)
  }
}

# Lists and maps
output "collection_functions" {
  value = {
    count     = length(local.tags)
    has_api   = contains(local.tags, "api")
    sorted    = sort(["pear", "apple", "plum"])
    first     = element(local.tags, 0)
    slice     = slice(local.tags, 0, 2)
    keys      = keys(local.prices)
    values    = values(local.prices)
    merged    = merge(local.prices, { fig = 8 })
    lookup    = lookup(local.prices, "kiwi", 0)
    distinct  = distinct(["a", "a", "b"])
    flattened = flatten([["a"], ["b", "c"]])
  }
}

# Encoding
output "encoding_functions" {
  value = {
    from_json = jsondecode(local.json).port
    to_json   = jsonencode({ name = "app", ports = [80, 443] })
    base64    = base64encode("hello")
    md5       = md5("hello")
  }
}

# Network math
output "network_functions" {
  value = {
    subnet_1 = cidrsubnet("10.0.0.0/16", 8, 1)
    subnet_2 = cidrsubnet("10.0.0.0/16", 8, 2)
    host     = cidrhost("10.0.1.0/24", 5)
  }
}

# Fallbacks
output "fallback_functions" {
  value = {
    first_non_empty = coalesce("", "fallback")
    try_safe        = try(local.prices["kiwi"], "none")
  }
}

# Write a file, so you can read it back with file() in the console.
resource "local_file" "demo" {
  filename = "${path.module}/demo.json"
  content  = jsonencode({ app = trimspace(local.name), tags = local.tags })
}
