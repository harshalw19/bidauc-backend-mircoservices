# outputs.tf
output "lbc_role_arn" {
  value = aws_iam_role.lbc.arn
}

output "eso_role_arn" {
  value = aws_iam_role.eso.arn
}