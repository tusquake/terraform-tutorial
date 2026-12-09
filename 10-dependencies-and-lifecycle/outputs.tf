output "config_path" {
  value = local_file.config.filename
}

output "pet_name" {
  value = random_pet.name.id
}
