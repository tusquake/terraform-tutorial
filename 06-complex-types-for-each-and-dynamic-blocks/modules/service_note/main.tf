terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = ">= 2.5, < 3.0"
    }
  }
}

variable "name" {
  description = "Service name."
  type        = string
}

variable "team" {
  description = "Owning team."
  type        = string
}

variable "out_dir" {
  description = "Folder to write into."
  type        = string
}

resource "local_file" "note" {
  filename = "${var.out_dir}/note-${var.name}.txt"
  content  = "${var.name} is owned by ${var.team}\n"
}

output "path" {
  description = "Path of the note."
  value       = local_file.note.filename
}
