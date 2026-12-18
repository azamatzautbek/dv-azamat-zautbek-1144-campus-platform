terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state in S3 (bucket created once by ops/tf-state-bootstrap.sh).
  # Values come from backend.hcl (not committed): terraform init -backend-config=backend.hcl
  backend "s3" {}
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project = var.prefix
      Course  = "CSS4003"
      Owner   = "azamatzautbek"
      Managed = "terraform"
    }
  }
}
