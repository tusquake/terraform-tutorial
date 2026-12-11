# Contract tests for the module. They use command = plan, so nothing is created.
# Run from the module folder:  terraform test

variables {
  name        = "web"
  environment = "dev"
  out_dir     = "out-test"
  ports = {
    http = { port = 8080 }
  }
}

run "defaults_are_applied" {
  command = plan

  assert {
    condition     = var.ports["http"].protocol == "tcp" && var.ports["http"].public == false
    error_message = "optional() defaults were not applied to ports."
  }

  assert {
    condition     = var.resources.cpu == 1 && var.resources.memory_mb == 512
    error_message = "resources defaults were not applied."
  }
}

run "rejects_bad_name" {
  command = plan

  variables {
    name = "Web_Service"
  }

  expect_failures = [var.name]
}

run "prod_needs_two_replicas" {
  command = plan

  variables {
    environment = "prod"
    replicas    = 1
  }

  expect_failures = [var.replicas]
}

run "rejects_empty_ports" {
  command = plan

  variables {
    ports = {}
  }

  expect_failures = [local_file.config]
}
