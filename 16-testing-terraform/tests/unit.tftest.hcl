# Fast unit tests. Every run block uses command = plan, so nothing is created.
# Run with:  terraform test -filter=tests/unit.tftest.hcl

variables {
  app_name = "shop"
}

run "name_is_app_dash_environment" {
  command = plan

  variables {
    environment = "prod"
    replicas    = 2
  }

  assert {
    condition     = output.resource_name == "shop-prod"
    error_message = "Expected the name to be shop-prod."
  }
}

run "default_environment_is_dev" {
  command = plan

  assert {
    condition     = local_file.config.filename == "./out/shop-dev.txt"
    error_message = "Default file should be ./out/shop-dev.txt."
  }
}

# Variable validation: we EXPECT this failure. The run passes only if it happens.
run "rejects_bad_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [
    var.environment,
  ]
}

run "rejects_uppercase_app_name" {
  command = plan

  variables {
    app_name = "Shop"
  }

  expect_failures = [
    var.app_name,
  ]
}

# Precondition: prod with a single replica must be refused.
run "prod_needs_two_replicas" {
  command = plan

  variables {
    environment = "prod"
    replicas    = 1
  }

  expect_failures = [
    local_file.config,
  ]
}

# Check blocks only warn. Expect the check, and the run still passes.
run "dev_with_many_replicas_triggers_the_check" {
  command = plan

  variables {
    replicas = 5
  }

  expect_failures = [
    check.dev_is_small,
  ]
}
