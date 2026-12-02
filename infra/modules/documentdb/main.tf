# infra/modules/documentdb/main.tf
locals {
  name          = "${var.project}-${var.environment}-docdb"
  port          = 27017
  audit_exports = var.enable_audit_logs ? ["audit"] : []
}

# ─── Network: private subnets, ingress only from EKS ────────────────
resource "aws_docdb_subnet_group" "this" {
  name       = local.name
  subnet_ids = var.private_subnet_ids
}

resource "aws_security_group" "this" {
  name        = local.name
  description = "DocumentDB access from EKS workloads only"
  vpc_id      = var.vpc_id

  tags = {
    Name = local.name
  }
}

resource "aws_vpc_security_group_ingress_rule" "from_eks" {
  count = length(var.allowed_security_group_ids)

  security_group_id            = aws_security_group.this.id
  referenced_security_group_id = var.allowed_security_group_ids[count.index]
  from_port                    = local.port
  to_port                      = local.port
  ip_protocol                  = "tcp"
  description                  = "DocumentDB from EKS nodes"
}

# ─── Parameters ─────────────────────────────────────────────────────
resource "aws_docdb_cluster_parameter_group" "this" {
  name        = local.name
  family      = var.parameter_group_family
  description = "${local.name} cluster parameters"

  parameter {
    name  = "tls"
    value = "enabled"
  }

  parameter {
    name  = "audit_logs"
    value = var.enable_audit_logs ? "enabled" : "disabled"
  }
}

resource "aws_cloudwatch_log_group" "audit" {
  count             = var.enable_audit_logs ? 1 : 0
  name              = "/aws/docdb/${local.name}/audit"
  retention_in_days = var.log_retention_days
}

# ─── Credentials (alphanumeric only: safe inside connection URIs) ───
resource "random_password" "master" {
  length  = 32
  special = false
}

resource "random_password" "service" {
  for_each = var.databases
  length   = 32
  special  = false
}

# ─── Cluster + instances ────────────────────────────────────────────
resource "aws_docdb_cluster" "this" {
  cluster_identifier              = local.name
  engine                          = "docdb"
  engine_version                  = var.engine_version
  master_username                 = "bidaucadmin"
  master_password                 = random_password.master.result
  port                            = local.port
  db_subnet_group_name            = aws_docdb_subnet_group.this.name
  vpc_security_group_ids          = [aws_security_group.this.id]
  db_cluster_parameter_group_name = aws_docdb_cluster_parameter_group.this.name
  storage_encrypted               = true
  kms_key_id                      = var.kms_key_id
  backup_retention_period         = var.backup_retention_days
  preferred_backup_window         = "21:00-22:00"           # UTC = 02:30-03:30 IST
  preferred_maintenance_window    = "sun:22:30-sun:23:30"
  deletion_protection             = var.deletion_protection
  skip_final_snapshot             = var.skip_final_snapshot
  final_snapshot_identifier       = var.skip_final_snapshot ? null : "${local.name}-final"
  apply_immediately               = true
  enabled_cloudwatch_logs_exports = local.audit_exports

  depends_on = [aws_cloudwatch_log_group.audit]
}

resource "aws_docdb_cluster_instance" "this" {
  count = var.instance_count

  identifier                 = "${local.name}-${count.index + 1}"
  cluster_identifier         = aws_docdb_cluster.this.id
  instance_class             = var.instance_class
  engine                     = "docdb"
  promotion_tier             = count.index
  auto_minor_version_upgrade = true
}

# ─── Secrets Manager (names match the deployer's bidauc/* scope) ────
resource "aws_secretsmanager_secret" "master" {
  name                    = "bidauc/${var.environment}/docdb/master"
  recovery_window_in_days = var.secret_recovery_window_days
}

resource "aws_secretsmanager_secret_version" "master" {
  secret_id = aws_secretsmanager_secret.master.id
  secret_string = jsonencode({
    username = aws_docdb_cluster.this.master_username
    password = random_password.master.result
    host     = aws_docdb_cluster.this.endpoint
    port     = local.port
  })
}

resource "aws_secretsmanager_secret" "service" {
  for_each                = var.databases
  name                    = "bidauc/${var.environment}/${each.key}/docdb"
  recovery_window_in_days = var.secret_recovery_window_days
}

# The user itself is created later by an in-cluster Job (no Terraform resource for it)
resource "aws_secretsmanager_secret_version" "service" {
  for_each  = var.databases
  secret_id = aws_secretsmanager_secret.service[each.key].id
  secret_string = jsonencode({
    username = replace(each.key, "-", "_")
    password = random_password.service[each.key].result
    database = each.value
    host     = aws_docdb_cluster.this.endpoint
    port     = local.port
    uri      = "mongodb://${replace(each.key, "-", "_")}:${random_password.service[each.key].result}@${aws_docdb_cluster.this.endpoint}:${local.port}/${each.value}?tls=true&replicaSet=rs0&retryWrites=false"
  })
}