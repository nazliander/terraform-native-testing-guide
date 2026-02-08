# S3: Data lake landing zone

resource "aws_s3_bucket" "data_lake" {
  bucket = local.s3_bucket_name

  tags = merge(local.all_tags, {
    Name = local.s3_bucket_name
  })
}

resource "aws_s3_bucket_versioning" "data_lake" {
  count  = local.enable_versioning ? 1 : 0
  bucket = aws_s3_bucket.data_lake.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Auto-expire Athena query results to control storage costs
resource "aws_s3_bucket_lifecycle_configuration" "athena_results" {
  bucket = aws_s3_bucket.data_lake.id

  rule {
    id     = "expire-athena-results"
    status = "Enabled"

    filter {
      prefix = "athena-results/"
    }

    expiration {
      days = var.athena_query_result_ttl_days
    }
  }
}

# Glue Catalog: database and table

resource "aws_glue_catalog_database" "this" {
  name = local.glue_database_name
}

resource "aws_glue_catalog_table" "events" {
  database_name = aws_glue_catalog_database.this.name
  name          = local.glue_table_name

  table_type = "EXTERNAL_TABLE"

  parameters = {
    "classification" = var.data_format
    EXTERNAL         = "TRUE"
  }

  storage_descriptor {
    location      = "s3://${local.s3_bucket_name}/${local.raw_prefix}"
    input_format  = local.selected_serde.input_format
    output_format = local.selected_serde.output_format

    ser_de_info {
      serialization_library = local.selected_serde.serialization_lib
    }

    dynamic "columns" {
      for_each = var.table_columns
      content {
        name = columns.value.name
        type = columns.value.type
      }
    }
  }

  dynamic "partition_keys" {
    for_each = var.partition_keys
    content {
      name = partition_keys.value.name
      type = partition_keys.value.type
    }
  }
}

# Athena: workgroup and sample query

resource "aws_athena_workgroup" "this" {
  name = "${var.project_name}-${var.environment}"

  configuration {
    result_configuration {
      output_location = local.athena_output_location
    }

    enforce_workgroup_configuration = true
  }

  tags = local.all_tags
}

resource "aws_athena_named_query" "recent_events" {
  name      = "${var.project_name}-recent-events"
  workgroup = aws_athena_workgroup.this.id
  database  = aws_glue_catalog_database.this.name

  query = <<-EOQ
    SELECT event_id, event_type, created_at
    FROM "${local.glue_database_name}"."${local.glue_table_name}"
    WHERE year = CAST(YEAR(current_date) AS VARCHAR)
      AND month = LPAD(CAST(MONTH(current_date) AS VARCHAR), 2, '0')
    ORDER BY created_at DESC
    LIMIT 100;
  EOQ
}

# Lambda: S3 event processor (staging and prod only)

data "aws_iam_policy_document" "lambda_assume_role" {
  count = local.create_lambda ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  count = local.create_lambda ? 1 : 0

  name               = "${local.lambda_function_name}-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role[0].json

  tags = local.all_tags
}

data "aws_iam_policy_document" "lambda_permissions" {
  count = local.create_lambda ? 1 : 0

  # Read raw data from S3
  statement {
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [
      aws_s3_bucket.data_lake.arn,
      "${aws_s3_bucket.data_lake.arn}/${local.raw_prefix}*",
    ]
  }

  # Register new partitions in Glue
  statement {
    actions = [
      "glue:GetTable",
      "glue:GetDatabase",
      "glue:BatchCreatePartition",
      "glue:GetPartition",
    ]
    resources = ["*"]
  }

  statement {
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["arn:aws:logs:*:*:*"]
  }
}

resource "aws_iam_role_policy" "lambda" {
  count = local.create_lambda ? 1 : 0

  name   = "${local.lambda_function_name}-policy"
  role   = aws_iam_role.lambda[0].id
  policy = data.aws_iam_policy_document.lambda_permissions[0].json
}

resource "aws_lambda_function" "processor" {
  count = local.create_lambda ? 1 : 0

  function_name = local.lambda_function_name
  role          = aws_iam_role.lambda[0].arn
  handler       = "index.handler"
  runtime       = "python3.12"
  memory_size   = var.lambda_memory_mb
  timeout       = var.lambda_timeout_seconds

  # Placeholder; real code comes from a build artifact
  filename = "lambda.zip"

  environment {
    variables = {
      GLUE_DATABASE = local.glue_database_name
      GLUE_TABLE    = local.glue_table_name
      DATA_FORMAT   = var.data_format
      ENVIRONMENT   = var.environment
    }
  }

  tags = merge(local.all_tags, {
    Name = local.lambda_function_name
  })
}

resource "aws_lambda_permission" "s3_invoke" {
  count = local.create_lambda ? 1 : 0

  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.processor[0].function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.data_lake.arn
}

resource "aws_s3_bucket_notification" "trigger_lambda" {
  count  = local.create_lambda ? 1 : 0
  bucket = aws_s3_bucket.data_lake.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.processor[0].arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = local.raw_prefix
  }

  depends_on = [aws_lambda_permission.s3_invoke]
}
