# infra/bootstrap/outputs.tf
output "deployer_role_arn" {
  value = aws_iam_role.deployer.arn
}

output "permissions_boundary_arn" {
  value = aws_iam_policy.boundary.arn
}