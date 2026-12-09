output "counted_files" {
  description = "Paths made by count. Notice the list."
  value       = local_file.counted[*].filename
}

output "each_files" {
  description = "Paths made by for_each. Notice the map keys."
  value       = { for k, f in local_file.each : k => f.filename }
}

output "extra_created" {
  value = length(local_file.extra) > 0
}

output "bundle_size_bytes" {
  value = data.archive_file.bundle.output_size
}
