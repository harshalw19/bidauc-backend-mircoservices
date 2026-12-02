# infra/bootstrap/variables.tf
variable "aws_region" {
  type    = string
  default = "ap-south-1"
}

variable "state_bucket" {
  type    = string
  default = "bidauc-terraform-state"
}

variable "jenkins_role_name" {
  type    = string
  default = "bidauc-jenkins-ec2-role"
}

variable "admin_principal_arns" {
  description = "Your human admin IAM user/role ARN(s) allowed to assume the deployer"
  type        = list(string)
}

variable "budget_email" {
  description = "Email for budget alerts"
  type        = string
}

variable "monthly_budget_usd" {
  type    = number
  default = 400
}