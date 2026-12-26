mock_provider "aws" {
  mock_data "aws_rds_engine_version" {
    defaults = { version_actual = "14.25" }
  }
}
mock_provider "random" {}

variables {
  environment            = "test"
  namespace              = "test"
  rds_pg_username        = "testuser"
  cloudfront_oai_iam_arn = "arn:aws:iam::cloudfront:user/CloudFront Origin Access Identity TEST"
}

run "use_regional_postgres_patch" {
  command = plan

  assert {
    condition = (
      data.aws_rds_engine_version.postgres.latest &&
      data.aws_rds_engine_version.postgres.parameter_group_family == "postgres14" &&
      aws_db_instance.backend_db.engine_version == "14.25" &&
      aws_db_instance.backend_db.instance_class == "db.t3.micro" &&
      aws_db_instance.backend_db.parameter_group_name == "default.postgres14"
    )
    error_message = "The instance must use the latest orderable PostgreSQL 14 release for the regional instance class."
  }
}

run "use_another_regional_patch" {
  command = plan

  override_data {
    target = data.aws_rds_engine_version.postgres
    values = { version_actual = "14.24" }
  }

  assert {
    condition     = aws_db_instance.backend_db.engine_version == "14.24"
    error_message = "The regional catalog must drive patch selection."
  }
}

run "reject_major_upgrade" {
  command = plan

  override_data {
    target = data.aws_rds_engine_version.postgres
    values = { version_actual = "15.20" }
  }

  expect_failures = [data.aws_rds_engine_version.postgres]
}
