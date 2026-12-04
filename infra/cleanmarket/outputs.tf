# ============================================
# CleanMarket - Outputs: datos que usan script/*.sh y las pruebas V3.
# ============================================

output "aws_region" {
  value = var.aws_region
}

output "cluster_name" {
  value = aws_eks_cluster.main.name
}

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --name ${aws_eks_cluster.main.name} --region ${var.aws_region}"
}

output "node_group_name" {
  value = aws_eks_node_group.main.node_group_name
}

output "ecr_registry" {
  value = local.registry
}

output "rds_endpoint" {
  description = "Host de RDS (sin puerto); no cambia tras un failover Multi-AZ."
  value       = aws_db_instance.main.address
}

output "rds_identifier" {
  value = aws_db_instance.main.identifier
}

output "db_name" {
  value = aws_db_instance.main.db_name
}

output "db_admin_user" {
  value = aws_db_instance.main.username
}

output "db_admin_password" {
  value     = random_password.db_admin.result
  sensitive = true
}

output "db_app_user" {
  value = var.db_app_user
}

output "db_app_password" {
  value     = random_password.db_app.result
  sensitive = true
}

output "origin_verify_secret" {
  description = "Valor del header X-Origin-Verify que exige el Ingress."
  value       = random_password.origin_verify.result
  sensitive   = true
}

output "sg_alb_id" {
  value = aws_security_group.alb.id
}

output "sg_eks_id" {
  value = aws_security_group.eks.id
}

output "sg_rds_id" {
  value = aws_security_group.rds.id
}

output "sg_lambda_id" {
  value = aws_security_group.lambda.id
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "dynamodb_table_name" {
  value = aws_dynamodb_table.carrito.name
}

output "sqs_queue_url" {
  value = aws_sqs_queue.ordenes.url
}

output "sqs_dlq_url" {
  value = aws_sqs_queue.ordenes_dlq.url
}

output "lambda_function_names" {
  value = { for k, f in aws_lambda_function.app : k => f.function_name }
}

output "api_id" {
  value = aws_api_gateway_rest_api.main.id
}

output "api_url" {
  description = "URL base del stage prod (sin /api); el sitio la usa como apiBase."
  value       = aws_api_gateway_stage.prod.invoke_url
}

output "frontend_bucket" {
  description = "Bucket del sitio; lo crea script/publicar-frontend.sh (no Terraform)."
  value       = "${local.name}-frontend-${data.aws_caller_identity.current.account_id}"
}

output "vpce_dynamodb_id" {
  value = aws_vpc_endpoint.dynamodb.id
}
