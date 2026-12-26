data "aws_rds_engine_version" "postgres" {
  engine                 = "postgres"
  parameter_group_family = "postgres14"
  latest                 = true

  lifecycle {
    postcondition {
      condition     = startswith(self.version_actual, "14.")
      error_message = "Only PostgreSQL 14 patches are supported for the existing RDS parameter group."
    }
  }
}

# Verify the exact patch for this class in the provider's region. If the
# regional rollout is incomplete, refuse to select an older version.
data "aws_rds_orderable_db_instance" "postgres" {
  engine         = data.aws_rds_engine_version.postgres.engine
  engine_version = data.aws_rds_engine_version.postgres.version_actual
  instance_class = "db.t3.micro"
  storage_type   = "gp2"
  vpc            = true
}

resource "aws_db_instance" "backend_db" {
  identifier           = "hollybike-db"
  allocated_storage    = 10
  db_name              = "hollybike_db"
  engine               = data.aws_rds_orderable_db_instance.postgres.engine
  engine_version       = data.aws_rds_orderable_db_instance.postgres.engine_version
  instance_class       = data.aws_rds_orderable_db_instance.postgres.instance_class
  username             = var.rds_pg_username
  password             = random_password.master_password.result
  parameter_group_name = "default.${data.aws_rds_engine_version.postgres.parameter_group_family}"
  skip_final_snapshot  = true
  publicly_accessible  = true

  vpc_security_group_ids = [aws_security_group.database_security_group.id]

  tags = {
    Name = "${var.namespace}_Backend_DB_${var.environment}"
  }
}
