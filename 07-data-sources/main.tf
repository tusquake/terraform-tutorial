# DATA SOURCE: reads something that already exists. It never creates anything.
# Here we read a file that lives next to our code (settings.json).
data "local_file" "settings" {
  filename = "${path.module}/settings.json"
}

locals {
  # jsondecode turns a JSON string into a Terraform object we can read.
  settings = jsondecode(data.local_file.settings.content)
}

# A resource that uses what we read. If settings.json changes, this changes.
resource "local_file" "report" {
  filename = "${path.module}/report.txt"
  content  = <<-EOT
    team: ${local.settings.team}
    region: ${local.settings.region}
    replicas: ${local.settings.replicas}
  EOT
}
