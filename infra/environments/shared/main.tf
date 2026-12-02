# infra/environments/shared/main.tf
terraform {
  required_version = ">= 1.10.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  backend "s3" {
    bucket       = "bidauc-terraform-state"
    key          = "shared/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
    assume_role = {
      role_arn = "arn:aws:iam::853149252707:role/bidauc-terraform-deployer"
    }
  }
}

provider "aws" {
  region = "ap-south-1"
  assume_role {
    role_arn = "arn:aws:iam::853149252707:role/bidauc-terraform-deployer"
  }
  default_tags {
    tags = {
      Project     = "BidAuc"
      Environment = "shared"
      ManagedBy   = "Terraform"
      Owner       = "harshalw19"
    }
  }
}

locals {
  repositories = [
    "auth-service", "user-service", "job-service", "bid-service",
    "payment-service", "notification-service", "api-gateway",
  ]
}

module "ecr" {
  source       = "../../modules/ecr"
  project      = "bidauc"
  repositories = local.repositories
}

# Adopt the repos you created by hand. Remove this block after the first successful apply.
import {
  for_each = toset(local.repositories)
  to       = module.ecr.aws_ecr_repository.this[each.key]
  id       = "bidauc/${each.key}"
}

output "repository_urls" {
  value = module.ecr.repository_urls
}