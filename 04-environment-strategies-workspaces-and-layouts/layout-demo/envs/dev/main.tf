terraform {
  required_version = ">= 1.9"

  # Each environment has its OWN backend and therefore its OWN state.
  # With GCS you would add:
  #   backend "gcs" {
  #     bucket = "acme-tfstate"
  #     prefix = "app/dev"
  #   }
}

module "app" {
  # In real life pin a released version, for example:
  #   source = "git::https://example.com/acme/tf-modules.git//app?ref=v1.4.0"
  source = "../../modules/app"

  env      = "dev"
  replicas = 1
  size     = "small"
  out_dir  = "${path.module}/out"
}

output "files" {
  value = module.app.files
}
