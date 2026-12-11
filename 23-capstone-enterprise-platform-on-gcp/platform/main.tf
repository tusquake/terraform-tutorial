locals {
  name_prefix = "${var.app}-${var.environment}"

  labels = {
    app         = var.app
    environment = var.environment
    managed_by  = "terraform"
  }
}

# Bucket names are global, so add a random suffix to avoid clashes.
resource "random_id" "suffix" {
  byte_length = 3
}

# Tier 1: the network (VPC, subnet, firewall rules)
module "network" {
  source = "./modules/network"

  name_prefix = local.name_prefix
  region      = var.region
  web_cidr    = var.web_cidr
}

# Tier 2: the web servers (instance template + managed instance group)
module "compute" {
  source = "./modules/compute"

  name_prefix    = local.name_prefix
  zone           = var.zone
  machine_type   = var.machine_type
  instance_count = var.instance_count
  network_id     = module.network.network_id
  subnet_id      = module.network.subnet_id
  network_tag    = module.network.web_tag
  bucket_name    = module.storage.bucket_name
  labels         = local.labels
}

# Tier 3: storage (a bucket the web servers can read)
module "storage" {
  source = "./modules/storage"

  bucket_name = "${local.name_prefix}-assets-${random_id.suffix.hex}"
  region      = var.region
  labels      = local.labels
}

# Let the web servers read the bucket. Done here because it joins two modules.
resource "google_storage_bucket_iam_member" "web_can_read" {
  bucket = module.storage.bucket_name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${module.compute.service_account_email}"
}

# Guardrail that runs on every plan: warn (not fail) if the web range is wide open.
check "web_range_not_world" {
  assert {
    condition     = var.web_cidr != "0.0.0.0/0"
    error_message = "web_cidr is open to the whole internet. Use your own /32."
  }
}
