# Lesson 1: Basics of mock_provider + plan assertions
#
# mock_provider "aws" {} intercepts all aws_* resources. No API calls.
# command = plan runs a plan only, never creates anything.
# assert blocks validate computed values (locals, outputs).
#
# Run: terraform test -filter=tests/unit_basic.tftest.hcl

mock_provider "aws" {}

# S3 bucket naming convention

run "s3_bucket_name_follows_convention" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "prod"
  }

  assert {
    condition     = output.s3_bucket_name == "clickstream-prod-data-lake"
    error_message = "Bucket name should be {project}-{env}-data-lake"
  }
}

# Athena SQL doesn't allow hyphens in identifiers, so Glue names use underscores

run "glue_names_use_underscores" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "staging"
  }

  assert {
    condition     = output.glue_database_name == "clickstream_staging"
    error_message = "Glue database should be {project}_{env}"
  }

  assert {
    condition     = output.glue_table_name == "clickstream_events"
    error_message = "Glue table should be {project}_events"
  }
}

# Athena output location derives from the bucket name

run "athena_output_location_is_correct" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
  }

  assert {
    condition     = output.athena_output_location == "s3://clickstream-dev-data-lake/athena-results/"
    error_message = "Athena results should land in s3://{bucket}/athena-results/"
  }
}

# Raw data prefix changes per format so partitions stay organized

run "raw_prefix_includes_data_format" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    data_format  = "json"
  }

  assert {
    condition     = output.raw_data_prefix == "raw/json/"
    error_message = "Raw prefix should be raw/{format}/"
  }
}

run "raw_prefix_default_is_parquet" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
  }

  assert {
    condition     = output.raw_data_prefix == "raw/parquet/"
    error_message = "Default raw prefix should be raw/parquet/"
  }
}

# Wrong SerDe breaks every Athena query, so test all three mappings

run "parquet_serde_is_selected" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    data_format  = "parquet"
  }

  assert {
    condition     = output.selected_serde.serialization_lib == "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    error_message = "Parquet format should use ParquetHiveSerDe"
  }
}

run "json_serde_is_selected" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    data_format  = "json"
  }

  assert {
    condition     = output.selected_serde.serialization_lib == "org.openx.data.jsonserde.JsonSerDe"
    error_message = "JSON format should use JsonSerDe"
  }
}

run "csv_serde_is_selected" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    data_format  = "csv"
  }

  assert {
    condition     = output.selected_serde.serialization_lib == "org.apache.hadoop.hive.serde2.OpenCSVSerde"
    error_message = "CSV format should use OpenCSVSerde"
  }
}

# Tags flow to every resource; verify defaults are always present

run "default_tags_are_applied" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "prod"
  }

  assert {
    condition     = output.all_tags["Project"] == "clickstream"
    error_message = "Project tag should match project_name"
  }

  assert {
    condition     = output.all_tags["Environment"] == "prod"
    error_message = "Environment tag should match environment"
  }

  assert {
    condition     = output.all_tags["ManagedBy"] == "terraform"
    error_message = "ManagedBy tag should be 'terraform'"
  }

  assert {
    condition     = output.all_tags["DataFormat"] == "parquet"
    error_message = "DataFormat tag should reflect the chosen format"
  }
}

# User tags must be able to override defaults (e.g., a team-specific ManagedBy)

run "extra_tags_merge_and_override" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    extra_tags = {
      Team      = "data-eng"
      ManagedBy = "pulumi"
    }
  }

  assert {
    condition     = output.all_tags["ManagedBy"] == "pulumi"
    error_message = "User-provided tags should override defaults"
  }

  assert {
    condition     = output.all_tags["Team"] == "data-eng"
    error_message = "Extra tags should appear in merged output"
  }

  assert {
    condition     = output.all_tags["Project"] == "clickstream"
    error_message = "Default tags should still be present after merge"
  }
}
