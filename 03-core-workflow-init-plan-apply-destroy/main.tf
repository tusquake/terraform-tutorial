terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# Step A (first apply): create this file.
# Step B (change it): edit the content text, then plan and apply again.
resource "local_file" "notes" {
  filename = "${path.module}/notes.txt"
  content  = "Version 1 of my notes.\n"
}

# A second file, so you can see "create" and "update" at the same time.
resource "local_file" "todo" {
  filename = "${path.module}/todo.txt"
  content  = "1. Learn terraform init\n2. Learn terraform plan\n3. Learn terraform apply\n"
}
