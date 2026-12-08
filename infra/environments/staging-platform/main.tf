# main.tf
terraform {
  required_version = ">= 1.10.0"
  required_providers {
    aws        = { source = "hashicorp/aws", version = "~> 5.0" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 2.38" }
    helm       = { source = "hashicorp/helm", version = "~> 2.17" }
    http       = { source = "hashicorp/http", version = "~> 3.4" }
  }
  backend "s3" {
    bucket       = "bidauc-terraform-state"
    key          = "staging-platform/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
    assume_role = {
      role_arn = "arn:aws:iam::853149252707:role/bidauc-terraform-deployer"
    }
  }
}

provider "aws" {
  region = var.aws_region
  assume_role {
    role_arn = var.deployer_role_arn
  }
  default_tags {
    tags = {
      Project     = "BidAuc"
      Environment = var.environment
      ManagedBy   = "Terraform"
      Owner       = "harshalw2003"
      Stack       = "platform"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_eks_cluster" "this" {
  name = var.cluster_name
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  oidc_host  = replace(data.aws_eks_cluster.this.identity[0].oidc[0].issuer, "https://", "")
  oidc_arn   = "arn:aws:iam::${local.account_id}:oidc-provider/${local.oidc_host}"
  vpc_id     = data.aws_eks_cluster.this.vpc_config[0].vpc_id
}

# Kubernetes access uses your shell's AWS identity (your admin user has a cluster-admin access entry)
provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.aws_region]
  }
}

provider "helm" {
  kubernetes {
    host                   = data.aws_eks_cluster.this.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.aws_region]
    }
  }
}