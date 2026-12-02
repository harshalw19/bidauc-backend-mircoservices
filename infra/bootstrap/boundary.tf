# infra/bootstrap/boundary.tf
data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  jenkins_arn  = "arn:aws:iam::${local.account_id}:role/${var.jenkins_role_name}"
  deployer_arn = "arn:aws:iam::${local.account_id}:role/bidauc-terraform-deployer"
  boundary_arn = "arn:aws:iam::${local.account_id}:policy/bidauc-permissions-boundary"
}

# Ceiling for every IAM role Terraform creates (cluster, node, IRSA roles).
# Boundaries only cap permissions; a role gets nothing the boundary omits.
resource "aws_iam_policy" "boundary" {
  name        = "bidauc-permissions-boundary"
  description = "Max permissions for any role created by the Terraform deployer"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "WorkloadServiceCeiling"
        Effect = "Allow"
        Action = [
          "ec2:*", "eks:*", "ecr:*", "elasticloadbalancing:*", "autoscaling:*",
          "acm:*", "wafv2:*", "shield:*", "waf-regional:*",
          "logs:*", "cloudwatch:*", "secretsmanager:*", "ssm:*",
          "kms:*", "s3:*", "rds:*", "tag:*"
        ]
        Resource = "*"
      },
      {
        Sid      = "LoadBalancerControllerIamNeeds"
        Effect   = "Allow"
        Action   = ["iam:CreateServiceLinkedRole", "iam:GetServerCertificate", "iam:ListServerCertificates"]
        Resource = "*"
      }
    ]
  })
}