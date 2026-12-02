# infra/modules/eks/variables.tf
variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "cluster_version" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "permissions_boundary_arn" {
  type = string
}

variable "admin_principal_arns" {
  description = "IAM principals that get cluster-admin via EKS access entries"
  type        = list(string)
}

variable "api_allowed_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API endpoint"
  type        = list(string)
}

variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}

variable "node_min_size" {
  type = number
}

variable "node_max_size" {
  type = number
}

variable "node_desired_size" {
  type = number
}

variable "node_disk_size_gb" {
  type    = number
  default = 30
}

variable "log_retention_days" {
  type    = number
  default = 7
}