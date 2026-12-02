resource "aws_iam_policy" "jenkins_frontend_deploy" {
  name        = "bidauc-jenkins-frontend-deploy"
  description = "Frontend pipeline: sync build to frontend buckets, invalidate CloudFront"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListFrontendBuckets"
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
        Resource = "arn:aws:s3:::bidauc-*-frontend-*"
      },
      {
        Sid      = "WriteFrontendObjects"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = "arn:aws:s3:::bidauc-*-frontend-*/*"
      },
      {
        Sid      = "InvalidateCache"
        Effect   = "Allow"
        Action   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
        Resource = "arn:aws:cloudfront::${local.account_id}:distribution/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "jenkins_frontend_deploy" {
  role       = var.jenkins_role_name
  policy_arn = aws_iam_policy.jenkins_frontend_deploy.arn
}