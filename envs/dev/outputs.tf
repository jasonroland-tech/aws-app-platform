output "app_url" {
  value = !var.deploy_app ? "set deploy_app = true" : (local.https ? "https://${local.app_hostname}" : "http://${aws_lb.app[0].dns_name}")
}

output "cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "db_endpoint" {
  value = var.deploy_database ? aws_db_instance.this[0].address : "set deploy_database = true"
}

output "db_secret_arn" {
  value = var.deploy_database ? aws_db_instance.this[0].master_user_secret[0].secret_arn : null
}

# Copy and run this after Part 3's apply to prove the app tier can reach the database.
output "run_db_check" {
  value = var.deploy_database ? join(" ", [
    "aws ecs run-task --cluster ${aws_ecs_cluster.this.name}",
    "--launch-type FARGATE --task-definition ${aws_ecs_task_definition.db_check[0].family}",
    "--network-configuration 'awsvpcConfiguration={subnets=[${join(",", module.network.private_subnet_ids)}],securityGroups=[${aws_security_group.app.id}],assignPublicIp=DISABLED}'",
  ]) : null
}
