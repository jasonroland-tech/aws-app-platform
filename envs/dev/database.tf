resource "aws_db_subnet_group" "this" {
  count      = var.deploy_database ? 1 : 0
  name       = "${var.name}-db"
  subnet_ids = module.network.private_subnet_ids
}

resource "aws_db_instance" "this" {
  count          = var.deploy_database ? 1 : 0
  identifier     = "${var.name}-portal"
  engine         = "postgres"
  engine_version = "16"
  instance_class = "db.t4g.micro"

  db_name  = "portal"
  username = "portal_admin"
  # RDS creates the password and stores it in Secrets Manager. Nobody ever sees or types it.
  manage_master_user_password = true

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_subnet_group_name   = aws_db_subnet_group.this[0].name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false

  backup_retention_period         = 7 # point in time recovery to any second in the last 7 days
  auto_minor_version_upgrade      = true
  performance_insights_enabled    = true
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
  copy_tags_to_snapshot           = true

  # A standby in a second AZ with automatic failover when production like.
  # Deletion protection and a final snapshot stay off only so the lab can be torn down nightly.
  multi_az            = var.production_like
  deletion_protection = false
  skip_final_snapshot = true
}

# A one off container that checks the database is reachable from the app tier.
resource "aws_ecs_task_definition" "db_check" {
  count                    = var.deploy_database ? 1 : 0
  family                   = "db-check"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn

  container_definitions = jsonencode([{
    name      = "check"
    image     = "public.ecr.aws/docker/library/postgres:16-alpine"
    essential = true
    command   = ["pg_isready", "-h", aws_db_instance.this[0].address, "-p", "5432", "-d", "portal"]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.app.name
        awslogs-region        = var.region
        awslogs-stream-prefix = "db-check"
      }
    }
  }])
}
