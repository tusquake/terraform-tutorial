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

output "list_web_vms" {
  description = "Command that lists the web VMs (they have no public IP; reach them through IAP)."
  value       = "gcloud compute instances list --filter=\"name~${local.name_prefix}\" --project=${var.project_id}"
}
