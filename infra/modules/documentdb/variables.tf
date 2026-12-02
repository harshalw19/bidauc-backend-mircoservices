# infra/modules/documentdb/variables.tf
variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "allowed_security_group_ids" {
  description = "Security groups allowed to reach the database (the EKS nodes)"
  type        = list(string)
}

variable "engine_version" {
  type = string
}

variable "parameter_group_family" {
  type = string
}

variable "instance_class" {
  type = string
}

variable "instance_count" {
  type    = number
  default = 1
}

variable "backup_retention_days" {
  type    = number
  default = 1
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "skip_final_snapshot" {
  type    = bool
  default = true
}

variable "enable_audit_logs" {
  type    = bool
  default = false
}

variable "log_retention_days" {
  type    = number
  default = 7
}

variable "kms_key_id" {
  description = "Customer-managed KMS key; null uses the AWS-managed key"
  type        = string
  default     = null
}

variable "secret_recovery_window_days" {
  description = "0 = delete immediately (staging); 7-30 for production"
  type        = number
  default     = 0
}

variable "databases" {
  description = "service name => database name"
  type        = map(string)
}