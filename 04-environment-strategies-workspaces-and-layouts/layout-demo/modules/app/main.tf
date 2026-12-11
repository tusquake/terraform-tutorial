terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "env" {
  description = "Environment name, used in file names."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.env)
    error_message = "env must be dev, staging or prod."
  }
}

variable "replicas" {
  description = "How many fake servers (files) to create."
  type        = number
  default     = 1
}

variable "size" {
  description = "Fake machine size."
  type        = string
  default     = "small"
}

variable "out_dir" {
  description = "Folder to write files into."
  type        = string
}

resource "local_file" "server" {
  count = var.replicas

  filename = "${var.out_dir}/${var.env}-server-${count.index}.txt"
  content  = "env=${var.env} size=${var.size}\n"
}

output "files" {
  value = local_file.server[*].filename
}
