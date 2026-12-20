#################################################
##### Réplication cross-région des logs       ###
#################################################
# Seuls les objets écrits APRÈS l'activation de la règle sont répliqués :
# l'ALB dépend donc de cette ressource (voir alb.tf).

resource "aws_s3_bucket_replication_configuration" "logs" {
  bucket = awscc_s3_bucket.logs.bucket_name
  role   = local.replication_role_arn

  rule {
    id       = "replication-logs-alb"
    priority = 1
    status   = "Enabled"

    filter {
      prefix = "${var.alb_logs_prefix}/"
    }

    # Obligatoire avec un filtre (schéma V2) ; les suppressions ne sont pas
    # répliquées : la réplique garde la trace même si la source est effacée.
    delete_marker_replication {
      status = "Disabled"
    }

    destination {
      bucket        = awscc_s3_bucket.replica.arn
      storage_class = "ONEZONE_IA" # classe imposée par l'énoncé (Task 6)
    }
  }

  depends_on = [
    aws_iam_role_policy.replication,
    aws_s3_bucket_policy.replica,
  ]
}
