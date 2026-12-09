# A tiny stand-in module. Real modules would create a VPC; this one only
# shows the shape: variables in, resources inside, outputs out.
resource "terraform_data" "network" {
  input = {
    name   = "${var.name_prefix}-vpc"
    labels = var.labels
  }
}
