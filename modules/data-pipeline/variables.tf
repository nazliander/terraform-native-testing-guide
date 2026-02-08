variable "project_name" {
  description = "Used in resource naming and tags."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}[a-z0-9]$", var.project_name))
    error_message = "Must be 3-32 lowercase alphanumeric/hyphens, start with letter, end with letter or digit."
  }
}

variable "environment" {
  description = "Target environment: dev, staging, or prod."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Must be one of: dev, staging, prod."
  }
}

variable "aws_region" {
  description = "Used in ARN and S3 path construction."
  type        = string
  default     = "us-east-1"
}

variable "aws_account_id" {
  description = "Used in ARN construction."
  type        = string
  default     = "123456789012"
}

variable "data_format" {
  description = "Landing data format. Drives Glue SerDe selection."
  type        = string
  default     = "parquet"

  validation {
    condition     = contains(["parquet", "json", "csv"], var.data_format)
    error_message = "Must be one of: parquet, json, csv."
  }
}

variable "partition_keys" {
  description = "Glue table partition columns."
  type = list(object({
    name = string
    type = string
  }))
  default = [
    { name = "year", type = "string" },
    { name = "month", type = "string" },
    { name = "day", type = "string" },
  ]
}

variable "table_columns" {
  description = "Glue table schema columns."
  type = list(object({
    name = string
    type = string
  }))
  default = [
    { name = "event_id", type = "string" },
    { name = "event_type", type = "string" },
    { name = "payload", type = "string" },
    { name = "created_at", type = "timestamp" },
  ]
}

variable "lambda_memory_mb" {
  description = "Lambda processor memory in MB."
  type        = number
  default     = 256

  validation {
    condition     = var.lambda_memory_mb >= 128 && var.lambda_memory_mb <= 3008
    error_message = "Must be between 128 and 3008."
  }
}

variable "lambda_timeout_seconds" {
  description = "Lambda processor timeout in seconds."
  type        = number
  default     = 300

  validation {
    condition     = var.lambda_timeout_seconds >= 1 && var.lambda_timeout_seconds <= 900
    error_message = "Must be between 1 and 900."
  }
}

variable "enable_versioning" {
  description = "Enable S3 bucket versioning. Forced on in prod regardless."
  type        = bool
  default     = false
}

variable "athena_query_result_ttl_days" {
  description = "Retention days for Athena query results in S3."
  type        = number
  default     = 30

  validation {
    condition     = var.athena_query_result_ttl_days >= 1 && var.athena_query_result_ttl_days <= 365
    error_message = "Must be between 1 and 365."
  }
}

variable "extra_tags" {
  description = "Tags merged with defaults. Overrides on conflict."
  type        = map(string)
  default     = {}
}
