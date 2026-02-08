# Lesson 2: Testing branching logic (conditionals, count)
#
# count-based conditionals produce 0 or 1 resource instances.
# Test both sides of every branch: created AND skipped.
# A missed branch silently creates or drops resources with no error.
#
# Run: terraform test -filter=tests/unit_conditionals.tftest.hcl

mock_provider "aws" {}

# Dev uses ad-hoc Athena queries; no automated Lambda processing needed

run "dev_skips_lambda_processor" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
  }

  assert {
    condition     = output.create_lambda == false
    error_message = "Dev should not create a Lambda processor"
  }

  assert {
    condition     = output.lambda_function_name == ""
    error_message = "Lambda function name should be empty in dev"
  }

  assert {
    condition     = output.lambda_arn == ""
    error_message = "Lambda ARN should be empty in dev"
  }
}

# Staging needs Lambda to test the automated pipeline before prod

run "staging_creates_lambda_processor" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "staging"
  }

  assert {
    condition     = output.create_lambda == true
    error_message = "Staging should create a Lambda processor"
  }
}

run "prod_creates_lambda_processor" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "prod"
  }

  assert {
    condition     = output.create_lambda == true
    error_message = "Prod should create a Lambda processor"
  }
}

# Prod overrides enable_versioning to protect against accidental data loss

run "prod_forces_versioning_on" {
  command = plan

  variables {
    project_name      = "clickstream"
    environment       = "prod"
    enable_versioning = false   # user says false, prod overrides
  }

  assert {
    condition     = output.enable_versioning == true
    error_message = "Prod should force versioning on even when variable is false"
  }
}

# Non-prod envs respect the variable

run "dev_versioning_defaults_off" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
  }

  assert {
    condition     = output.enable_versioning == false
    error_message = "Dev should default to versioning off"
  }
}

run "dev_versioning_can_be_enabled" {
  command = plan

  variables {
    project_name      = "clickstream"
    environment       = "dev"
    enable_versioning = true
  }

  assert {
    condition     = output.enable_versioning == true
    error_message = "Dev should allow explicit versioning"
  }
}

run "staging_versioning_defaults_off" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "staging"
  }

  assert {
    condition     = output.enable_versioning == false
    error_message = "Staging should default to versioning off"
  }
}

# Athena workgroup has no conditional; verify it's never accidentally gated

run "athena_workgroup_always_created" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
  }

  assert {
    condition     = output.athena_workgroup_name == "clickstream-dev"
    error_message = "Athena workgroup should exist with {project}-{env} name"
  }
}

# Changing data_format should not affect which resources are created

run "format_change_does_not_affect_conditionals" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    data_format  = "csv"
  }

  assert {
    condition     = output.create_lambda == false
    error_message = "Data format should not affect Lambda creation logic"
  }

  assert {
    condition     = output.selected_serde.input_format == "org.apache.hadoop.mapred.TextInputFormat"
    error_message = "CSV should use TextInputFormat"
  }
}
