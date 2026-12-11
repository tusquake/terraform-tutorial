output "folder_ids" {
  description = "Folder name => folder id."
  value       = local.folder_ids
}

output "projects" {
  description = "Contract for downstream stacks: workload => project id and number."
  value = {
    for name, p in google_project.this : name => {
      project_id = p.project_id
      number     = p.number
    }
  }
}

output "project_ids" {
  description = "Planned project ids (known before apply). Handy for review."
  value       = local.project_ids
}
