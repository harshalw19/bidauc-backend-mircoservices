# infra/bootstrap/deployer.tf
resource "aws_iam_role" "deployer" {
  name                 = "bidauc-terraform-deployer"
  description          = "Assumed by Jenkins and the admin for Terraform runs"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = concat([local.jenkins_arn], var.admin_principal_arns) }
    }]
  })
}

# --- Policy 1: remote state (no access to bootstrap/ state) ---
resource "aws_iam_policy" "deployer_state" {
  name = "bidauc-deployer-state"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListStateBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation", "s3:GetBucketVersioning", "s3:GetEncryptionConfiguration"]
        Resource = "arn:aws:s3:::${var.state_bucket}"
      },
      {
        Sid    = "EnvironmentStateObjects"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = [
          for env in ["shared","staging", "staging-platform", "production", "production-platform"] :
          "arn:aws:s3:::${var.state_bucket}/${env}/*"
        ]
      }
    ]
  })
}

# --- Policy 2: infrastructure (service wildcards, region- and name-scoped) ---
resource "aws_iam_policy" "deployer_infra" {
  name = "bidauc-deployer-infra"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "RegionalServices"
        Effect = "Allow"
        Action = [
          "ec2:*", "eks:*", "rds:*", "kms:*", "logs:*", "cloudwatch:*", "sns:*",
          "autoscaling:*", "ssm:Get*", "ssm:Describe*", "ssm:List*",
          "elasticloadbalancing:Describe*", "tag:GetResources"
        ]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:RequestedRegion" = var.aws_region }
        }
      },
      {
        Sid      = "EcrAuthToken"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid      = "EcrBidaucRepos"
        Effect   = "Allow"
        Action   = "ecr:*"
        Resource = "arn:aws:ecr:${var.aws_region}:${local.account_id}:repository/bidauc/*"
      },
      {
        Sid      = "SecretsUnderBidaucPrefix"
        Effect   = "Allow"
        Action   = "secretsmanager:*"
        Resource = "arn:aws:secretsmanager:${var.aws_region}:${local.account_id}:secret:bidauc/*"
      },
      {
        Sid      = "SecretsList"
        Effect   = "Allow"
        Action   = "secretsmanager:ListSecrets"
        Resource = "*"
      },
      {
        Sid      = "FrontendBuckets"
        Effect   = "Allow"
        Action   = "s3:*"
        Resource = ["arn:aws:s3:::bidauc-*-frontend-*", "arn:aws:s3:::bidauc-*-frontend-*/*"]
      },
      {
        Sid      = "CloudFrontGlobal"
        Effect   = "Allow"
        Action   = "cloudfront:*"
        Resource = "*"
      },
      {
        Sid      = "DecodeDeniedMessages"
        Effect   = "Allow"
        Action   = "sts:DecodeAuthorizationMessage"
        Resource = "*"
      }
    ]
  })
}

# --- Policy 3: IAM, constrained by boundary and name prefix ---
resource "aws_iam_policy" "deployer_iam" {
  name = "bidauc-deployer-iam"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "RolesOnlyWithBoundary"
        Effect = "Allow"
        Action = [
          "iam:CreateRole", "iam:PutRolePermissionsBoundary", "iam:AttachRolePolicy",
          "iam:DetachRolePolicy", "iam:PutRolePolicy", "iam:DeleteRolePolicy"
        ]
        Resource  = "arn:aws:iam::${local.account_id}:role/bidauc-*"
        Condition = { StringEquals = { "iam:PermissionsBoundary" = local.boundary_arn } }
      },
      {
        Sid    = "ManageBidaucRoles"
        Effect = "Allow"
        Action = [
          "iam:DeleteRole", "iam:GetRole", "iam:UpdateRole", "iam:UpdateAssumeRolePolicy",
          "iam:TagRole", "iam:UntagRole", "iam:ListRolePolicies", "iam:GetRolePolicy",
          "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole"
        ]
        Resource = "arn:aws:iam::${local.account_id}:role/bidauc-*"
      },
      {
        Sid    = "ManageBidaucPolicies"
        Effect = "Allow"
        Action = [
          "iam:CreatePolicy", "iam:DeletePolicy", "iam:GetPolicy", "iam:GetPolicyVersion",
          "iam:ListPolicyVersions", "iam:CreatePolicyVersion", "iam:DeletePolicyVersion",
          "iam:TagPolicy", "iam:UntagPolicy"
        ]
        Resource = "arn:aws:iam::${local.account_id}:policy/bidauc-*"
      },
      {
        Sid    = "EksOidcProviders"
        Effect = "Allow"
        Action = [
          "iam:CreateOpenIDConnectProvider", "iam:DeleteOpenIDConnectProvider",
          "iam:GetOpenIDConnectProvider", "iam:TagOpenIDConnectProvider",
          "iam:UpdateOpenIDConnectProviderThumbprint", "iam:AddClientIDToOpenIDConnectProvider"
        ]
        Resource = "arn:aws:iam::${local.account_id}:oidc-provider/oidc.eks.${var.aws_region}.amazonaws.com/*"
      },
      {
        Sid       = "PassBidaucRolesToServices"
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = "arn:aws:iam::${local.account_id}:role/bidauc-*"
        Condition = { StringEquals = { "iam:PassedToService" = ["eks.amazonaws.com", "ec2.amazonaws.com", "rds.amazonaws.com"] } }
      },
      {
        Sid      = "ServiceLinkedRoles"
        Effect   = "Allow"
        Action   = "iam:CreateServiceLinkedRole"
        Resource = "*"
        Condition = {
          StringEquals = {
            "iam:AWSServiceName" = [
              "eks.amazonaws.com", "eks-nodegroup.amazonaws.com", "elasticloadbalancing.amazonaws.com",
              "rds.amazonaws.com", "autoscaling.amazonaws.com"
            ]
          }
        }
      },
      {
        Sid      = "ReadIam"
        Effect   = "Allow"
        Action   = ["iam:Get*", "iam:List*"]
        Resource = "*"
      },
      {
        Sid      = "ProtectGuardrailPolicies"
        Effect   = "Deny"
        Action   = ["iam:CreatePolicyVersion", "iam:SetDefaultPolicyVersion", "iam:DeletePolicy", "iam:DeletePolicyVersion"]
        Resource = [local.boundary_arn, "arn:aws:iam::${local.account_id}:policy/bidauc-deployer-*"]
      },
      {
        Sid    = "ProtectDeployerAndJenkinsRoles"
        Effect = "Deny"
        Action = [
          "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:PutRolePolicy", "iam:DeleteRolePolicy",
          "iam:UpdateAssumeRolePolicy", "iam:DeleteRole", "iam:PutRolePermissionsBoundary"
        ]
        Resource = [local.deployer_arn, local.jenkins_arn]
      },
      {
        Sid      = "NeverStripBoundary"
        Effect   = "Deny"
        Action   = "iam:DeleteRolePermissionsBoundary"
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "deployer" {
  for_each = {
    state = aws_iam_policy.deployer_state.arn
    infra = aws_iam_policy.deployer_infra.arn
    iam   = aws_iam_policy.deployer_iam.arn
  }
  role       = aws_iam_role.deployer.name
  policy_arn = each.value
}

# Jenkins keeps only: ECR push (existing) + permission to assume the deployer
resource "aws_iam_policy" "jenkins_assume_deployer" {
  name = "bidauc-jenkins-assume-deployer"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "sts:AssumeRole"
      Resource = local.deployer_arn
    }]
  })
}

resource "aws_iam_role_policy_attachment" "jenkins_assume_deployer" {
  role       = var.jenkins_role_name
  policy_arn = aws_iam_policy.jenkins_assume_deployer.arn
}