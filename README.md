# Native Terraform Testing with `mock_provider`

Unit test Terraform module logic without deploying anything. Requires Terraform >= 1.7. No external tools, no credentials, no cost.

**Example module:** S3 data lake -> Glue catalog -> Athena workgroup -> Lambda processor.

---

## Table of Contents

1. [What is `terraform test`?](#what-is-terraform-test)
2. [What `mock_provider` solves](#what-mock_provider-solves)
3. [The computed attribute problem](#the-computed-attribute-problem)
4. [Lesson 1: Basics](#lesson-1-basics)
5. [Lesson 2: Testing conditionals](#lesson-2-testing-conditionals)
6. [Lesson 3: Validating inputs with `expect_failures`](#lesson-3-validating-inputs-with-expect_failures)
7. [Lesson 4: Custom mock defaults](#lesson-4-custom-mock-defaults)
8. [Key patterns for data engineering modules](#key-patterns-for-data-engineering-modules)
9. [Limitations](#limitations)
10. [Quick reference](#quick-reference)

---

## What is `terraform test`?

Terraform's built-in test framework. It runs `.tftest.hcl` files that live alongside your module. Each file contains:

- **`run` blocks** - individual test cases, executed top-to-bottom
- **`assert` blocks** - conditions that must be true
- **`command`** - `plan` (default) or `apply`
- **`variables`** - inputs for that test case

```hcl
run "my_first_test" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
  }

  assert {
    condition     = output.s3_bucket_name == "clickstream-dev-data-lake"
    error_message = "Bucket name should follow naming convention"
  }
}
```

### Where test files live

```
modules/data-pipeline/
├── main.tf
├── variables.tf
├── outputs.tf
├── locals.tf
├── versions.tf
└── tests/
    ├── unit_basic.tftest.hcl
    ├── unit_conditionals.tftest.hcl
    ├── unit_validation.tftest.hcl
    └── mocks/
        └── aws_defaults.tfmock.hcl
```

Run from the module directory:

```bash
cd modules/data-pipeline
terraform init -backend=false
terraform test
```

Filter to one file:

```bash
terraform test -filter=tests/unit_basic.tftest.hcl
```

### `plan` vs `apply`

| | `plan` | `apply` |
|---|---|---|
| Speed | Fast | Slower |
| Use case | Logic validation, naming, SerDe mapping | Actual resource behavior |
| With mocks | Perfect for unit tests | Works too, mocks intercept API calls |

For unit tests, always use `command = plan`. Faster and sufficient for testing module logic.

---

## What `mock_provider` solves

Without mocks, `terraform test` needs real AWS credentials and makes real API calls. For a data pipeline that means:

- S3 buckets created and needing cleanup
- Glue catalog entries lingering if teardown fails
- Lambda deployment packages must exist
- IAM roles created in your account
- Minutes per run, real AWS charges

One line fixes all of this:

```hcl
mock_provider "aws" {}
```

Every `aws_*` resource is intercepted. `aws_s3_bucket.data_lake` is "created" instantly with mock attribute values. All locals, outputs, and resource arguments compute normally. Tests finish in seconds.

---

## The computed attribute problem

Mock provider fills computed attributes (values that normally come from AWS APIs) with random strings:

```
aws_s3_bucket.data_lake.arn  -> "fu7jn5ma"    # not a real ARN
aws_lambda_function.processor[0].arn -> "k9x2p1"
```

### When this matters for data pipelines

Random mock values are fine for testing locals and computed outputs (bucket names, Glue DB names, tag merging). They break when:

- **IAM policies reference bucket ARNs** - `"${aws_s3_bucket.data_lake.arn}/${local.raw_prefix}*"` becomes `"fu7jn5ma/raw/parquet/*"`
- **Your module parses ARNs** - `split(":", arn)` fails on random strings
- **Assertions check resource IDs** - `output.lambda_arn` returns gibberish

### The fix: `mock_resource`

```hcl
mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::clickstream-mock-data-lake"
    }
  }
}
```

See [Lesson 4](#lesson-4-custom-mock-defaults) and `tests/mocks/aws_defaults.tfmock.hcl` for the full set.

---

## Lesson 1: Basics

**File:** `tests/unit_basic.tftest.hcl`

### What we test

Data engineering modules have lots of computed naming and config logic. Good unit test targets:

1. **S3 bucket naming** - `"{project}-{env}-data-lake"`
2. **Glue names use underscores** - hyphens break Athena SQL identifiers
3. **Athena output location** - derived from bucket name
4. **Raw data prefix** - changes per `data_format` (`raw/parquet/`, `raw/json/`, etc.)
5. **SerDe mapping** - each format maps to a different Hive SerDe library
6. **Tag merging** - defaults present, user tags override

### Example: testing SerDe selection

Wrong SerDe means every Athena query returns garbage. This is pure logic, no cloud API:

```hcl
mock_provider "aws" {}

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
```

### Takeaway

Outputs from `locals` (naming conventions, SerDe mappings, tag merges) are fully testable with `command = plan`. These are the highest-value unit tests for data engineering modules because naming mistakes silently break Athena queries and cross-service references.

---

## Lesson 2: Testing conditionals

**File:** `tests/unit_conditionals.tftest.hcl`

Data pipeline modules often gate resources on environment. Test both sides of every branch.

### What we test

1. **Lambda processor** - created in staging/prod (automated processing), skipped in dev (ad-hoc queries)
2. **S3 versioning** - forced on in prod (data recovery), user-controlled in dev/staging
3. **Athena workgroup** - always created (verify no accidental gating)
4. **Format independence** - changing `data_format` shouldn't affect Lambda creation

### Example: prod overrides versioning

```hcl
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
```

### Why this matters

Environment-gated resources are a common bug source:
- Missing Lambda in staging means you can't test automation before prod
- Missing versioning in prod means no recovery from accidental overwrites
- A wrong `count` expression silently skips resources with no error

---

## Lesson 3: Validating inputs with `expect_failures`

**File:** `tests/unit_validation.tftest.hcl`

### How it works

```hcl
run "rejects_invalid_data_format" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
    data_format  = "avro"       # no SerDe mapping exists
  }

  expect_failures = [
    var.data_format,            # this validation should fire
  ]
}
```

Test passes if validation rejects the input. Fails if the plan succeeds (bad input wasn't caught).

### What we test

| Test | Invalid input | Why it matters |
|---|---|---|
| Bad environment | `"production"` | Misnamed resources across S3/Glue/Lambda |
| Unsupported format | `"avro"` | No SerDe mapping, Glue table misconfigured |
| Uppercase project | `"MyProject"` | S3 bucket names must be lowercase |
| Short project name | `"ab"` | Too short for meaningful naming |
| Leading digit | `"1click"` | Invalid for Glue database names |
| Lambda memory 64 | `64` | Below AWS minimum (128 MB) |
| Lambda memory 4096 | `4096` | Above AWS maximum (3008 MB) |
| Timeout 0 | `0` | Below minimum (1s) |
| Timeout 901 | `901` | Above maximum (900s) |
| Athena TTL 0 | `0` | No expiration, results pile up |
| Athena TTL 400 | `400` | Beyond 1-year cap |

### Takeaway

Bad `data_format` doesn't just break the Glue table; it breaks every Athena query downstream. Catching it at plan time is orders of magnitude cheaper than debugging a broken pipeline in production.

---

## Lesson 4: Custom mock defaults

**File:** `tests/mocks/aws_defaults.tfmock.hcl`

### When you need them

| Scenario | Custom defaults needed? |
|---|---|
| Testing naming (bucket name, Glue DB) | No, these are locals |
| Testing tag merging | No, also locals |
| Asserting on `aws_s3_bucket.data_lake.arn` | Yes, need valid ARN |
| IAM policy builds `"${bucket.arn}/*"` | Yes, random string + `/*` is useless |
| Lambda ARN in S3 notification | Yes, notification config uses it |

### How to reference the file

**`source` directive (recommended):**

```hcl
mock_provider "aws" {
  source = "./tests/mocks"
}
```

Loads all `.tfmock.hcl` files from the directory.

**Inline (one-off overrides):**

```hcl
mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::my-specific-test-bucket"
    }
  }
}
```

**Data sources use `mock_data`**, not `mock_resource`:

```hcl
mock_data "aws_iam_policy_document" {
  defaults = {
    json = "{\"Version\":\"2012-10-17\",\"Statement\":[...]}"
  }
}
```

---

## Key patterns for data engineering modules

### Naming conventions

Data pipelines wire services together by name. A naming bug silently breaks cross-service references.

```hcl
# Verify the S3 -> Glue -> Athena naming chain
assert {
  condition = output.s3_bucket_name == "clickstream-prod-data-lake"
}
assert {
  condition = output.glue_database_name == "clickstream_prod"
}
assert {
  condition = output.athena_output_location == "s3://clickstream-prod-data-lake/athena-results/"
}
```

### SerDe / format mappings

Data format determines the entire Glue table config. Test every supported format.

```hcl
run "parquet_serde" {
  variables { data_format = "parquet" }
  assert {
    condition = output.selected_serde.serialization_lib == "...ParquetHiveSerDe"
  }
}
run "json_serde" {
  variables { data_format = "json" }
  assert {
    condition = output.selected_serde.serialization_lib == "...JsonSerDe"
  }
}
```

### Environment-gated resources

Test that each environment gets exactly the resources it should:

```
dev:     no Lambda, no versioning by default
staging: Lambda, no versioning by default
prod:    Lambda, versioning forced on
```

### Validation boundaries

For numeric ranges (memory, timeout, TTL), test values just outside each boundary:

```hcl
run "rejects_memory_below_min" {
  variables { lambda_memory_mb = 64 }     # min is 128
  expect_failures = [var.lambda_memory_mb]
}
run "rejects_memory_above_max" {
  variables { lambda_memory_mb = 4096 }   # max is 3008
  expect_failures = [var.lambda_memory_mb]
}
```

### Tag propagation

Verify tags flow consistently and user overrides work:

```hcl
variables {
  extra_tags = { CostCenter = "data-eng-42" }
}
assert {
  condition = output.all_tags["CostCenter"] == "data-eng-42"
}
```

---

## Limitations

### What mocks can't catch

| What | Why | Data pipeline example |
|---|---|---|
| API errors | Mocks skip AWS APIs | S3 bucket name taken globally |
| IAM issues | No real IAM evaluation | Lambda can't read S3 due to missing policy |
| Glue schema mismatches | No catalog validation | Column types don't match actual Parquet |
| Athena query syntax | No query engine | Named query has SQL errors |
| Lambda runtime errors | No invocation | Handler crashes on real events |
| Cross-account access | No real networking | Glue in account A unreachable from B |
| S3 event delivery | No real notifications | Filter prefix doesn't match object keys |

### When you still need real infra

- **Glue + Athena integration** - does the schema work end-to-end?
- **Lambda integration** - does the handler process real S3 events?
- **IAM smoke test** - can Lambda actually read S3 and write to Glue?
- **Cross-service wiring** - does S3 notification actually trigger Lambda?

### Testing strategy

| Layer | Tool | Speed | Cost | Catches |
|---|---|---|---|---|
| Unit | `terraform test` + `mock_provider` | Seconds | Free | Logic, naming, conditionals, validation |
| Contract | `terraform test` + real provider | Minutes | Low | Provider schema compatibility |
| Integration | Terratest / real apply | Minutes | Medium | Cross-service wiring, IAM |
| E2E | Custom harness | Minutes-hours | Medium | Data flows through the full pipeline |

Unit tests are your first line of defense. They catch naming bugs, SerDe misconfigs, and missing resources instantly, before any AWS bill.

---

## Quick reference

### File extensions

| Extension | Purpose |
|---|---|
| `.tftest.hcl` | Test files with `run` blocks |
| `.tfmock.hcl` | Mock resource defaults |

### Commands

```bash
terraform init -backend=false        # no backend needed for unit tests
terraform test                       # run all tests
terraform test -filter=tests/unit_basic.tftest.hcl   # one file
terraform test -verbose              # detailed output
```

### Test file structure

```hcl
mock_provider "aws" {}

run "test_name" {
  command = plan

  variables {
    project_name = "clickstream"
    environment  = "dev"
  }

  assert {
    condition     = <bool>
    error_message = "..."
  }

  # OR: expect validation to reject this input
  expect_failures = [var.data_format]
}
```

### Module design for testability

```
locals.tf     <- Pure logic: naming, SerDe, conditionals. Easy to test.
variables.tf  <- Validation rules. Test with expect_failures.
main.tf       <- Resources with count/for_each. Test conditional counts.
outputs.tf    <- Expose locals and resource attrs. Assert targets.
```

### Versions

- `mock_provider`: Terraform >= 1.7.0
- `terraform test` (without mocking): Terraform >= 1.6.0
