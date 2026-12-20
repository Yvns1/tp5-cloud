terraform {
  required_version = ">= 1.6.2"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0, < 5.59.0"
    }
    # Buckets S3 via l'API Cloud Control (voir s3-logs.tf).
    awscc = {
      source  = "hashicorp/awscc"
      version = "~> 1.0"
    }
  }
}
