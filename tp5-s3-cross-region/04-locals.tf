locals {
  tags_map = merge({
    "esgi:env"        = var.env
    "esgi:country"    = "fr"
    "esgi:app_name"   = "web"
    "esgi:team"       = "src"
    "esgi:deployment" = "terraform"
    "esgi:projet"     = "tp5-s3-cross-region"
  }, var.tags_override)

  name       = "esgi-tp5-${var.env}"
  account_id = data.aws_caller_identity.current.account_id

  # Noms de buckets uniques dans tout AWS : numéro de compte + région.
  logs_bucket_name    = "tp5-logs-${local.account_id}-${var.aws_region}"
  replica_bucket_name = "tp5-logs-${local.account_id}-${var.replica_region}"
}
