output "network_name" {
  description = "Name of the VPC."
  value       = module.network.network_name
}

output "instance_group" {
  description = "Self link of the managed instance group."
  value       = module.compute.instance_group
}

output "bucket_name" {
  description = "Name of the assets bucket."
  value       = module.storage.bucket_name
}

output "find_web_ips" {
  description = "Command that lists the web VM addresses."
  value       = "gcloud compute instances list --filter=\"name~${local.name_prefix}\" --format=\"table(name,networkInterfaces[0].accessConfigs[0].natIP)\""
}
