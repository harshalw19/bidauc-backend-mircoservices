# infra/environments/staging/main.tf

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
      tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
      random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "BidAuc"
      Environment = "staging"
      ManagedBy   = "Terraform"
      Owner       = "harshalw19"
    }
  }
  assume_role {
    role_arn = "arn:aws:iam::853149252707:role/bidauc-terraform-deployer"
  }
}

# infra/environments/staging/main.tf (append below provider block)

module "vpc" {
  source = "../../modules/vpc"

  project              = var.project
  environment          = var.environment
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  single_nat_gateway   = var.single_nat_gateway
}

data "aws_caller_identity" "current" {}

# module "frontend_cdn" {
#   source        = "../../modules/frontend-cdn"
#   project       = var.project
#   environment   = var.environment
#   bucket_name   = "${var.project}-${var.environment}-frontend-${data.aws_caller_identity.current.account_id}"
#   force_destroy = true
# }


module "eks" {
  source = "../../modules/eks"

  project                  = var.project
  environment              = var.environment
  cluster_version          = var.eks_cluster_version
  private_subnet_ids       = module.vpc.private_subnet_ids
  permissions_boundary_arn = var.permissions_boundary_arn
  admin_principal_arns     = concat([var.deployer_role_arn], var.admin_principal_arns)
  api_allowed_cidrs        = var.api_allowed_cidrs
  node_instance_types      = [var.eks_node_instance_type]
  node_min_size            = var.eks_node_min_size
  node_max_size            = var.eks_node_max_size
  node_desired_size        = var.eks_node_desired_size
}

module "documentdb" {
  source = "../../modules/documentdb"

  project                    = var.project
  environment                = var.environment
  vpc_id                     = module.vpc.vpc_id
  private_subnet_ids         = module.vpc.private_subnet_ids
  allowed_security_group_ids = [module.eks.cluster_security_group_id]
  engine_version             = var.docdb_engine_version
  parameter_group_family     = var.docdb_parameter_group_family
  instance_class             = var.docdb_instance_class
  instance_count             = 1
  databases                  = var.docdb_databases
}