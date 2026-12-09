terraform {
  required_version = ">= 1.5"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# Step 1 of the demo: this is the ORIGINAL name of the resource.
resource "local_file" "old_name" {
  filename = "${path.module}/hello.txt"
  content  = "hello state\n"
}

# Step 2 of the demo (kept as a comment until you reach it):
# rename the resource, and tell Terraform with a moved block.
#
# resource "local_file" "greeting" {
#   filename = "${path.module}/hello.txt"
#   content  = "hello state\n"
# }
#
# moved {
#   from = local_file.old_name
#   to   = local_file.greeting
# }

# Step 3 of the demo: import something that already exists.
# Uncomment the next two blocks when you reach step 3.
#
# resource "random_integer" "lucky" {
#   min = 1
#   max = 100
# }
#
# import {
#   to = random_integer.lucky
#   id = "42,1,100"
# }
