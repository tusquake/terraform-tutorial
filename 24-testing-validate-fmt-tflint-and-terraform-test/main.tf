locals {
  # The one naming rule for everything in this config.
  resource_name = "${var.app_name}-${var.environment}"
}

resource "local_file" "config" {
  filename = "${path.module}/out/${local.resource_name}.txt"
  content  = "app=${var.app_name}\nenv=${var.environment}\n"
}
