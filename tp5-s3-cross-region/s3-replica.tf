#################################################
##### Bucket réplique (région de secours)     ###
#################################################
# Même construction que le bucket source (voir s3-logs.tf), dans la région de
# secours : provider awscc.replica pour le bucket, aws.replica pour sa politique.

resource "awscc_s3_bucket" "replica" {
  provider = awscc.replica

  bucket_name = local.replica_bucket_name

  # Versioning : exigé aussi côté destination.
  versioning_configuration = {
    status = "Enabled"
  }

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

  tags = local.awscc_tags_replica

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

  lifecycle {
    precondition {
      condition     = var.replica_region != var.aws_region
      error_message = "replica_region doit être différente de aws_region (réplication cross-région)."
    }
  }
}

data "aws_iam_policy_document" "replica" {
  statement {
    sid       = "RefusSansTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [awscc_s3_bucket.replica.arn, "${awscc_s3_bucket.replica.arn}/*"]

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

resource "aws_s3_bucket_policy" "replica" {
  provider = aws.replica
  bucket   = awscc_s3_bucket.replica.bucket_name
  policy   = data.aws_iam_policy_document.replica.json
}
