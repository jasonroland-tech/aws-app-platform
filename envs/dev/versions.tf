terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Remote state in S3 with native locking (no DynamoDB table needed since Terraform 1.10).
  # The bucket name includes the account ID, so it's passed at init:
  #   terraform init -backend-config="bucket=lakeview-tfstate-<dev account id>"
  backend "s3" {
    key          = "app-platform/dev.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = "lakeview-patient-portal"
      Environment = var.environment
      Owner       = "platform-team"
      DataClass   = "phi" # tagged as if it held patient data, so policies and cost reports can find it
      ManagedBy   = "terraform"
    }
  }
}
