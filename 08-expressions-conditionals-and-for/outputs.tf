output "total_cpu" {
  value = local.total_cpu
}

output "greeting" {
  value = local.greeting
}

output "machine_size" {
  value = local.machine_size
}

output "replica_count" {
  value = local.replica_count
}

output "upper_names" {
  value = local.upper_names
}

output "long_names" {
  value = local.long_names
}

output "name_lengths" {
  value = local.name_lengths
}

output "port_labels" {
  value = local.port_labels
}

output "server_ips" {
  value = local.server_ips
}

output "demo_stored" {
  value = terraform_data.demo.output
}
