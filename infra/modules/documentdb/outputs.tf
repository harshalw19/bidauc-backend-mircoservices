# infra/modules/documentdb/outputs.tf
output "endpoint" {
  value = aws_docdb_cluster.this.endpoint
}

output "reader_endpoint" {
  value = aws_docdb_cluster.this.reader_endpoint
}

output "port" {
  value = local.port
}

output "security_group_id" {
  value = aws_security_group.this.id
}

output "master_secret_arn" {
  value = aws_secretsmanager_secret.master.arn
}

output "service_secret_arns" {
  value = { for k, s in aws_secretsmanager_secret.service : k => s.arn }
}