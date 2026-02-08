output "s3_bucket_name" {
  description = "Data lake S3 bucket name."
  value       = local.s3_bucket_name
}

output "glue_database_name" {
  description = "Glue catalog database name."
  value       = local.glue_database_name
}

output "glue_table_name" {
  description = "Glue catalog table name."
  value       = local.glue_table_name
}

output "athena_output_location" {
  description = "S3 path for Athena query results."
  value       = local.athena_output_location
}

output "raw_data_prefix" {
  description = "S3 key prefix for raw landing data."
  value       = local.raw_prefix
}

output "selected_serde" {
  description = "Hive SerDe config for the chosen data format."
  value       = local.selected_serde
}

output "create_lambda" {
  description = "Whether the Lambda processor is created."
  value       = local.create_lambda
}

output "enable_versioning" {
  description = "Whether S3 versioning is enabled."
  value       = local.enable_versioning
}

output "all_tags" {
  description = "Merged tags (defaults + extra_tags)."
  value       = local.all_tags
}

output "s3_bucket_arn" {
  description = "Data lake S3 bucket ARN."
  value       = aws_s3_bucket.data_lake.arn
}

output "lambda_function_name" {
  description = "Lambda processor name. Empty if not created."
  value       = local.create_lambda ? aws_lambda_function.processor[0].function_name : ""
}

output "lambda_arn" {
  description = "Lambda processor ARN. Empty if not created."
  value       = local.create_lambda ? aws_lambda_function.processor[0].arn : ""
}

output "athena_workgroup_name" {
  description = "Athena workgroup name."
  value       = aws_athena_workgroup.this.name
}
