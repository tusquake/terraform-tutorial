locals {
  # Math and string expressions.
  base_cpu  = 2
  total_cpu = local.base_cpu * 3 + 1
  greeting  = "Hello, ${upper(var.environment)}!"

  # CONDITIONAL: condition ? value_if_true : value_if_false
  is_prod       = var.environment == "prod"
  machine_size  = local.is_prod ? "large" : "small"
  replica_count = local.is_prod ? 5 : 1

  # FOR (list -> list): shout every name.
  upper_names = [for n in var.names : upper(n)]

  # FOR with a filter: keep only names longer than 3 letters.
  long_names = [for n in var.names : n if length(n) > 3]

  # FOR (list -> map): name => its length.
  name_lengths = { for n in var.names : n => length(n) }

  # FOR over a map: build "web:80" strings.
  port_labels = [for svc, port in var.ports : "${svc}:${port}"]

  # SPLAT: grab one field from every item in a list of objects.
  servers = [
    { name = "a", ip = "10.0.0.1" },
    { name = "b", ip = "10.0.0.2" },
  ]
  server_ips = local.servers[*].ip
}

# terraform_data is a built-in resource. It only stores values in state.
resource "terraform_data" "demo" {
  input = {
    greeting = local.greeting
    size     = local.machine_size
    replicas = local.replica_count
  }
}
