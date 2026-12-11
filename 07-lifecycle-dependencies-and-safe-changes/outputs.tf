output "config_path" {
  value = local_file.config.filename
}

output "pet_name" {
  value = random_pet.name.id
}

output "service_id" {
  description = "Changes every time terraform_data.service is replaced."
  value       = terraform_data.service.id
}
