# Lesson 4: Custom mock defaults
#
# Problem: mock_provider fills computed attributes (IDs, ARNs) with random
# strings like "fu7jn5ma". This breaks when your module parses ARNs, builds
# IAM policies from bucket ARNs, or you assert on resource IDs.
#
# Fix: mock_resource blocks supply realistic values for computed attributes.
#
# Usage in a test file:
#
#   mock_provider "aws" {
#     source = "./tests/mocks"    # loads all .tfmock.hcl files here
#   }

mock_resource "aws_s3_bucket" {
  defaults = {
    id                          = "clickstream-mock-data-lake"
    arn                         = "arn:aws:s3:::clickstream-mock-data-lake"
    bucket                      = "clickstream-mock-data-lake"
    bucket_domain_name          = "clickstream-mock-data-lake.s3.amazonaws.com"
    bucket_regional_domain_name = "clickstream-mock-data-lake.s3.us-east-1.amazonaws.com"
    hosted_zone_id              = "Z3AQBSTGFYJSTF"
    region                      = "us-east-1"
  }
}

mock_resource "aws_s3_bucket_versioning" {
  defaults = {
    id     = "clickstream-mock-data-lake"
    bucket = "clickstream-mock-data-lake"
  }
}

mock_resource "aws_s3_bucket_lifecycle_configuration" {
  defaults = {
    id     = "clickstream-mock-data-lake"
    bucket = "clickstream-mock-data-lake"
  }
}

mock_resource "aws_s3_bucket_notification" {
  defaults = {
    id     = "clickstream-mock-data-lake"
    bucket = "clickstream-mock-data-lake"
  }
}

mock_resource "aws_glue_catalog_database" {
  defaults = {
    id         = "123456789012:clickstream_mock"
    arn        = "arn:aws:glue:us-east-1:123456789012:database/clickstream_mock"
    catalog_id = "123456789012"
    name       = "clickstream_mock"
  }
}

mock_resource "aws_glue_catalog_table" {
  defaults = {
    id            = "123456789012:clickstream_mock:clickstream_events"
    arn           = "arn:aws:glue:us-east-1:123456789012:table/clickstream_mock/clickstream_events"
    catalog_id    = "123456789012"
    database_name = "clickstream_mock"
    name          = "clickstream_events"
  }
}

mock_resource "aws_athena_workgroup" {
  defaults = {
    id  = "clickstream-mock"
    arn = "arn:aws:athena:us-east-1:123456789012:workgroup/clickstream-mock"
  }
}

mock_resource "aws_athena_named_query" {
  defaults = {
    id = "mock-query-id-12345678"
  }
}

mock_resource "aws_iam_role" {
  defaults = {
    id          = "clickstream-mock-processor-role"
    arn         = "arn:aws:iam::123456789012:role/clickstream-mock-processor-role"
    name        = "clickstream-mock-processor-role"
    create_date = "2024-01-01T00:00:00Z"
    unique_id   = "AROA1234567890EXAMPLE"
  }
}

mock_resource "aws_iam_role_policy" {
  defaults = {
    id   = "clickstream-mock-processor-role:clickstream-mock-processor-policy"
    name = "clickstream-mock-processor-policy"
    role = "clickstream-mock-processor-role"
  }
}

mock_resource "aws_lambda_function" {
  defaults = {
    arn              = "arn:aws:lambda:us-east-1:123456789012:function:clickstream-mock-processor"
    function_name    = "clickstream-mock-processor"
    invoke_arn       = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:123456789012:function:clickstream-mock-processor/invocations"
    last_modified    = "2024-01-01T00:00:00.000+0000"
    qualified_arn    = "arn:aws:lambda:us-east-1:123456789012:function:clickstream-mock-processor:$LATEST"
    source_code_hash = "mock+hash+base64=="
    version          = "$LATEST"
  }
}

mock_resource "aws_lambda_permission" {
  defaults = {
    id            = "AllowS3Invoke"
    statement_id  = "AllowS3Invoke"
    function_name = "clickstream-mock-processor"
  }
}

# Data sources use mock_data, not mock_resource
mock_data "aws_iam_policy_document" {
  defaults = {
    id   = "mock-policy-document-id"
    json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"sts:AssumeRole\"],\"Principal\":{\"Service\":\"lambda.amazonaws.com\"}}]}"
  }
}
