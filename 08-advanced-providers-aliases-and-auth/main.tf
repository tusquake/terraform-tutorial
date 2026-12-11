# 1. A resource that uses the DEFAULT provider configuration.
resource "local_file" "primary" {
  filename = "${path.module}/out/primary.txt"
  content  = "made by the default provider\n"
}

# 2. A resource that picks an ALIAS with the "provider" meta-argument.
resource "local_file" "secondary" {
  provider = local.secondary
  filename = "${path.module}/out/secondary.txt"
  content  = "made by local.secondary\n"
}

# 3. A module that receives provider configurations from us.
#    The map key is the name INSIDE the module, the value is OUR configuration.
module "writer_default" {
  source = "./modules/writer"
  name   = "one"

  providers = {
    local.alt = local.secondary
  }
}

module "writer_other" {
  source = "./modules/writer"
  name   = "two"

  providers = {
    local     = local
    local.alt = local.secondary
  }
}

# 4. Provider-defined functions from the built-in "terraform" provider
#    (no download, no account needed). Syntax: provider::<name>::<function>(...)
locals {
  as_hcl = provider::terraform::encode_expr({
    region = "us-central1"
    zones  = ["a", "b"]
  })

  decoded = provider::terraform::decode_tfvars("project = \"demo\"\ncount = 3")
}
