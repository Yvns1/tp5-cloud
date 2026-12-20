# Région principale : serveur web, ALB et bucket des logs source.
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.tags_map
  }
}

# Buckets S3 (voir s3-logs.tf) : provider awscc, mêmes régions.
provider "awscc" {
  region = var.aws_region
}

provider "awscc" {
  alias  = "replica"
  region = var.replica_region
}

# Région de secours : bucket qui reçoit la réplique des logs.
provider "aws" {
  alias  = "replica"
  region = var.replica_region

  default_tags {
    tags = local.tags_map
  }
}
