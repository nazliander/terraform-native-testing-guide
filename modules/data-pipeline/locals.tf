locals {
  # Naming
  s3_bucket_name     = "${var.project_name}-${var.environment}-data-lake"
  glue_database_name = "${var.project_name}_${var.environment}"
  glue_table_name    = "${var.project_name}_events"

  # S3 paths
  raw_prefix             = "raw/${var.data_format}/"
  athena_output_location = "s3://${local.s3_bucket_name}/athena-results/"

  # Dev uses ad-hoc queries only, so no Lambda processor
  create_lambda = var.environment != "dev"

  # Prod needs versioning for data recovery; other envs follow the variable
  enable_versioning = var.environment == "prod" ? true : var.enable_versioning

  # Each data format needs a different Hive SerDe for Glue/Athena to read it
  serde_info = {
    parquet = {
      input_format      = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
      output_format     = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"
      serialization_lib = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }
    json = {
      input_format      = "org.apache.hadoop.mapred.TextInputFormat"
      output_format     = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"
      serialization_lib = "org.openx.data.jsonserde.JsonSerDe"
    }
    csv = {
      input_format      = "org.apache.hadoop.mapred.TextInputFormat"
      output_format     = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"
      serialization_lib = "org.apache.hadoop.hive.serde2.OpenCSVSerde"
    }
  }

  selected_serde = local.serde_info[var.data_format]

  # User-provided tags override defaults on key conflict
  default_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
    DataFormat  = var.data_format
  }

  all_tags = merge(local.default_tags, var.extra_tags)

  lambda_function_name = "${var.project_name}-${var.environment}-processor"
  lambda_arn_prefix    = "arn:aws:lambda:${var.aws_region}:${var.aws_account_id}:function"
}
