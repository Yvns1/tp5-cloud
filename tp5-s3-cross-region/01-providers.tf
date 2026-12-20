# Région principale : serveur web, ALB et bucket des logs source.
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.tags_map
  }
}

# Région de secours : bucket qui reçoit la réplique des logs.
provider "aws" {
  alias  = "replica"
  region = var.replica_region

  default_tags {
    tags = local.tags_map
  }
}
