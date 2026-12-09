# Resource 1: makes a random 8 character id.
resource "random_id" "suffix" {
  byte_length = 4
}

# Resource 2: a password-like string. (Fake, for learning only.)
resource "random_password" "demo" {
  length  = 16
  special = false
}

# Resource 3: a file. It refers to resource 1, so Terraform builds resource 1 first.
resource "local_file" "report" {
  filename = "${path.module}/report-${random_id.suffix.hex}.txt"
  content  = "Suffix is ${random_id.suffix.hex}\nPassword length is ${random_password.demo.length}\n"
}

# Alias demo: a second copy of the same provider, with a different name.
provider "local" {
  alias = "second"
}

resource "local_file" "from_second_provider" {
  provider = local.second
  filename = "${path.module}/second.txt"
  content  = "I was made by the aliased provider.\n"
}
