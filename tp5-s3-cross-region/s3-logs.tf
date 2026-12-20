#################################################
##### Bucket source : access logs de l'ALB    ###
#################################################
# Bucket créé par le provider awscc (API Cloud Control) et non par aws_s3_bucket :
# le provider aws relit toujours la configuration Object Lock du bucket
# (s3:GetBucketObjectLockConfiguration), refusée par la SCP du Learner Lab,
# quelle que soit la version (5.58, 5.100, 6.0 testées le 20/12/2026).
# Versioning, chiffrement SSE-S3, blocage public et propriétaire unique sont
# déclarés dans la même ressource.

resource "awscc_s3_bucket" "logs" {
  bucket_name = local.logs_bucket_name

  # Versioning : prérequis de la réplication.
  versioning_configuration = {
    status = "Enabled"
  }

  # SSE-S3 : seul chiffrement accepté par les access logs de l'ALB (pas de KMS).
  bucket_encryption = {
    server_side_encryption_configuration = [{
      server_side_encryption_by_default = {
        sse_algorithm = "AES256"
      }
    }]
  }

  public_access_block_configuration = {
    block_public_acls       = true
    block_public_policy     = true
    ignore_public_acls      = true
    restrict_public_buckets = true
  }

  ownership_controls = {
    rules = [{
      object_ownership = "BucketOwnerEnforced"
    }]
  }

  tags = local.awscc_tags_logs

  # awscc n'a pas de force_destroy : au destroy, le bucket est vidé (toutes
  # versions) juste avant sa suppression. Ses dépendants (politique, règle de
  # réplication, ALB) sont déjà détruits : plus aucune écriture n'arrive.
  # Si la suppression échoue malgré tout, le bucket reste dans le state et un
  # nouveau terraform destroy rejoue le vidage.
  provisioner "local-exec" {
    when        = destroy
    interpreter = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"]
    command     = "& ./scripts/vider-bucket.ps1 -Bucket '${self.bucket_name}'; if (-not $?) { exit 1 }; exit $LASTEXITCODE"
  }
}

data "aws_iam_policy_document" "logs" {
  # Le service ELB de la région n'écrit que sous le préfixe des logs de ce compte.
  statement {
    sid       = "EcritureLogsALB"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${awscc_s3_bucket.logs.arn}/${var.alb_logs_prefix}/AWSLogs/${local.account_id}/*"]

    principals {
      type        = "AWS"
      identifiers = [data.aws_elb_service_account.main.arn]
    }
  }

  # Refuse tout accès qui n'utilise pas TLS.
  statement {
    sid       = "RefusSansTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [awscc_s3_bucket.logs.arn, "${awscc_s3_bucket.logs.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "logs" {
  bucket = awscc_s3_bucket.logs.bucket_name
  policy = data.aws_iam_policy_document.logs.json
}
