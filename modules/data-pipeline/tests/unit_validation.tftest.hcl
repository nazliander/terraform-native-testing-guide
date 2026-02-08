# Lesson 3: Testing input validation with expect_failures
#
# expect_failures lists variables whose validation should reject the input.
# Test passes if the expected error fires. Fails if the plan succeeds.
# This catches broken or missing validation before bad config hits production.
#
# Run: terraform test -filter=tests/unit_validation.tftest.hcl

mock_provider "aws" {}

# "production" is not in [dev, staging, prod]

run "rejects_invalid_environment" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "production"
  }

  expect_failures = [
    var.environment,
  ]
}

# No SerDe mapping for avro

run "rejects_invalid_data_format" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    data_format  = "avro"
  }

  expect_failures = [
    var.data_format,
  ]
}

# S3 bucket names must be lowercase

run "rejects_uppercase_project_name" {
  command = plan

  variables {
    project_name = "MyProject"
    environment  = "dev"
  }

  expect_failures = [
    var.project_name,
  ]
}

# Regex requires at least 3 chars

run "rejects_short_project_name" {
  command = plan

  variables {
    project_name = "ab"
    environment  = "dev"
  }

  expect_failures = [
    var.project_name,
  ]
}

# Must start with a letter (Glue database names can't start with digits)

run "rejects_project_name_starting_with_digit" {
  command = plan

  variables {
    project_name = "1clickstream"
    environment  = "dev"
  }

  expect_failures = [
    var.project_name,
  ]
}

# AWS Lambda minimum is 128 MB

run "rejects_lambda_memory_below_minimum" {
  command = plan

  variables {
    project_name     = "clickstream"
    environment      = "dev"
    lambda_memory_mb = 64
  }

  expect_failures = [
    var.lambda_memory_mb,
  ]
}

# AWS Lambda maximum is 3008 MB

run "rejects_lambda_memory_above_maximum" {
  command = plan

  variables {
    project_name     = "clickstream"
    environment      = "dev"
    lambda_memory_mb = 4096
  }

  expect_failures = [
    var.lambda_memory_mb,
  ]
}

# Timeout must be >= 1s

run "rejects_lambda_timeout_zero" {
  command = plan

  variables {
    project_name           = "clickstream"
    environment            = "dev"
    lambda_timeout_seconds = 0
  }

  expect_failures = [
    var.lambda_timeout_seconds,
  ]
}

# AWS Lambda max timeout is 900s (15 min)

run "rejects_lambda_timeout_over_limit" {
  command = plan

  variables {
    project_name           = "clickstream"
    environment            = "dev"
    lambda_timeout_seconds = 901
  }

  expect_failures = [
    var.lambda_timeout_seconds,
  ]
}

# Query results need at least 1 day retention

run "rejects_athena_ttl_zero" {
  command = plan

  variables {
    project_name                 = "clickstream"
    environment                  = "dev"
    athena_query_result_ttl_days = 0
  }

  expect_failures = [
    var.athena_query_result_ttl_days,
  ]
}

# Cap at 365 days to avoid unbounded storage growth

run "rejects_athena_ttl_over_year" {
  command = plan

  variables {
    project_name                 = "clickstream"
    environment                  = "dev"
    athena_query_result_ttl_days = 400
  }

  expect_failures = [
    var.athena_query_result_ttl_days,
  ]
}
