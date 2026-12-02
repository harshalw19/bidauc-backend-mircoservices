# infra/environments/staging/variables.tf

variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ap-south-1"
}

variable "environment" {
  description = "Environment name — used in resource naming and tagging"
  type        = string
  default     = "staging"
}

variable "project" {
  description = "Project name — used in resource naming"
  type        = string
  default     = "bidauc"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "availability_zones" {
  description = "List of availability zones to use"
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (one per AZ)"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets (one per AZ)"
  type        = list(string)
}

variable "eks_cluster_version" {
  description = "Kubernetes version for EKS cluster"
  type        = string
}

variable "eks_node_instance_type" {
  description = "EC2 instance type for EKS worker nodes"
  type        = string
}

variable "eks_node_min_size" {
  description = "Minimum number of EKS worker nodes"
  type        = number
}

variable "eks_node_max_size" {
  description = "Maximum number of EKS worker nodes"
  type        = number
}

variable "eks_node_desired_size" {
  description = "Desired number of EKS worker nodes"
  type        = number
}

variable "single_nat_gateway" {
  description = "Use a single NAT gateway to reduce cost in non-production environments"
  type        = bool
  default     = true
}

variable "deployer_role_arn" {
  type    = string
  default = "arn:aws:iam::853149252707:role/bidauc-terraform-deployer"
}

variable "permissions_boundary_arn" {
  type    = string
  default = "arn:aws:iam::853149252707:policy/bidauc-permissions-boundary"
}

variable "admin_principal_arns" {
  description = "Human IAM principals that get kubectl admin"
  type        = list(string)
}

variable "api_allowed_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API"
  type        = list(string)
}

variable "docdb_engine_version" {
  type = string
}

variable "docdb_parameter_group_family" {
  type = string
}

variable "docdb_instance_class" {
  type = string
}

variable "docdb_databases" {
  type = map(string)
}