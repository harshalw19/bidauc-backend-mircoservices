# infra/environments/staging/backend.tf

terraform {
  backend "s3" {
    bucket         = "bidauc-terraform-state"
    key            = "staging/terraform.tfstate"
    region         = "ap-south-1"
    encrypt        = true
    use_lockfile = true
     assume_role = {
      role_arn = "arn:aws:iam::853149252707:role/bidauc-terraform-deployer"
    }
  }
}