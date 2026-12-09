output "greeting_file" {
  description = "Path of the file Terraform created."
  value       = local_file.greeting.filename
}

output "stored_message" {
  description = "The value kept inside terraform_data (its input)."
  value       = terraform_data.say_hello.output
}
