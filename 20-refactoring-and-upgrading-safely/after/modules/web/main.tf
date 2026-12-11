variable "size" {
  description = "Size of the web server."
  type        = string
}

resource "terraform_data" "server" {
  input = {
    role = "web"
    size = var.size
  }
}

output "server_id" {
  description = "Id of the web server."
  value       = terraform_data.server.id
}
