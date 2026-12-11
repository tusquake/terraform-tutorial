# Level 1 folders sit directly under the organization.
resource "google_folder" "top" {
  for_each     = local.top_folders
  display_name = each.key
  parent       = local.org_parent
}

# Level 2 folders sit under a level 1 folder.
resource "google_folder" "child" {
  for_each     = local.child_folders
  display_name = each.key
  parent       = google_folder.top[each.value].name
}

locals {
  # One lookup map so projects do not care which level a folder is on.
  folder_ids = merge(
    { for k, f in google_folder.top : k => f.folder_id },
    { for k, f in google_folder.child : k => f.folder_id },
  )
}
