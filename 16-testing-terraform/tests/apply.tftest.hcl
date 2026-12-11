# Integration-style test. command = apply really creates the resources,
# then Terraform destroys them when the file finishes (in reverse order).
# Here "real" means a local file, so it is free and safe.

variables {
  app_name = "shop"
}

run "create_the_file" {
  command = apply

  variables {
    environment = "staging"
    replicas    = 2
  }

  assert {
    condition     = fileexists(local_file.config.filename)
    error_message = "The config file should exist after apply."
  }
}

# A later run sees the state left by the earlier one.
run "content_is_what_we_expect" {
  command = apply

  variables {
    environment = "staging"
    replicas    = 2
  }

  assert {
    condition     = strcontains(file(local_file.config.filename), "replicas=2")
    error_message = "The file should say replicas=2."
  }
}
