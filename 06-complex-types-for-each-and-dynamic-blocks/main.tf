locals {
  # ---- try / can: safe handling of messy input ---------------------------
  extra   = try(jsondecode(var.extra_json), {})
  retries = try(local.extra.retries, 1)

  # ---- setproduct: every service in every environment --------------------
  # The key is built from names, so it stays the same when the list order changes.
  deployments = {
    for pair in setproduct(keys(var.services), var.environments) :
    "${pair[0]}-${pair[1]}" => {
      service = pair[0]
      env     = pair[1]
    }
  }

  # ---- nested for + flatten: one row per (service, port) -----------------
  # Step 1: a list of lists  ->  [[{...},{...}], [{...}], []]
  # Step 2: flatten makes it one flat list
  # Step 3: the outer for turns it into a map with a stable key
  service_ports = {
    for row in flatten([
      for name, svc in var.services : [
        for port in svc.ports : {
          key     = "${name}-${port}"
          service = name
          port    = port
        }
      ]
    ]) : row.key => row
  }

  # ---- grouping with "..." : several services per team -------------------
  services_by_team = {
    for name, svc in var.services : svc.team => name...
  }

  # ---- merge: defaults plus overrides, last one wins ---------------------
  base_env = { TZ = "UTC", LOG_LEVEL = "warn" }
}

# ---- for_each over a map built by setproduct, with templatefile ----------
resource "local_file" "deployment" {
  for_each = local.deployments

  filename = "${path.module}/out/${each.key}.yaml"
  content = templatefile("${path.module}/templates/service.tftpl", {
    service  = each.value.service
    env      = each.value.env
    team     = var.services[each.value.service].team
    ports    = var.services[each.value.service].ports
    env_vars = merge(local.base_env, var.services[each.value.service].env_vars)
    retries  = local.retries
  })
}

# ---- for_each over a flattened, stably keyed map ---------------------------
resource "local_file" "port_note" {
  for_each = local.service_ports

  filename = "${path.module}/out/port-${each.key}.txt"
  content  = "${each.value.service} listens on ${each.value.port}\n"
}

# ---- for_each over a module call ------------------------------------------
module "note" {
  source   = "./modules/service_note"
  for_each = var.services

  name    = each.key
  team    = each.value.team
  out_dir = "${path.module}/out"
}

# ---- dynamic block: a repeated nested block, used legitimately -------------
# archive_file has a nested block "source". We need one per port note.
data "archive_file" "bundle" {
  type        = "zip"
  output_path = "${path.module}/out/bundle.zip"

  dynamic "source" {
    for_each = local.service_ports
    content {
      filename = "${source.key}.txt"
      content  = "${source.value.service}:${source.value.port}"
    }
  }
}
