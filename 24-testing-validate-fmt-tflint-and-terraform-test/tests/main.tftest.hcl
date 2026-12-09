# Run with:  terraform test
# Every run block below uses command = plan, so nothing is created.

variables {
  app_name = "shop"
}

run "name_is_app_dash_environment" {
  command = plan

  variables {
    environment = "prod"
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

run "file_content_mentions_the_app" {
  command = plan

  assert {
    condition     = strcontains(local_file.config.content, "app=shop")
    error_message = "File content should contain app=shop."
  }
}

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
