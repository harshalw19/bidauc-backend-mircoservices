# output "frontend_bucket" {
#   value = module.frontend_cdn.bucket_name
# }

# output "frontend_distribution_id" {
#   value = module.frontend_cdn.distribution_id
# }

# output "frontend_url" {
#   value = "https://${module.frontend_cdn.domain_name}"
# }


output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "eks_cluster_security_group_id" {
  value = module.eks.cluster_security_group_id
}

output "eks_oidc_provider_arn" {
  value = module.eks.oidc_provider_arn
}

output "docdb_endpoint" {
  value = module.documentdb.endpoint
}

output "docdb_service_secret_arns" {
  value = module.documentdb.service_secret_arns
}