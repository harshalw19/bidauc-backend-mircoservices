# variables.tf
variable "aws_region" {
  type    = string
  default = "ap-south-1"
}

variable "environment" {
  type    = string
  default = "staging"
}

variable "cluster_name" {
  type    = string
  default = "bidauc-staging-eks"
}

variable "deployer_role_arn" {
  type    = string
  default = "arn:aws:iam::853149252707:role/bidauc-terraform-deployer"
}

variable "permissions_boundary_arn" {
  type    = string
  default = "arn:aws:iam::853149252707:policy/bidauc-permissions-boundary"
}

variable "lbc_chart_version" {
  type = string
}

variable "lbc_app_version" {
  description = "Controller app version with v prefix, e.g. v3.6.3. Selects the matching IAM policy file."
  type        = string
}

variable "eso_chart_version" {
  type = string
}

variable "argocd_chart_version" {
  type = string
}