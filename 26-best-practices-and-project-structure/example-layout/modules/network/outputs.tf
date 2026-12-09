output "network_name" {
  description = "Name of the network."
  value       = terraform_data.network.output.name
}
