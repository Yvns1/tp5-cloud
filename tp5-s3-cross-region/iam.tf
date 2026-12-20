#################################################
##### Choix des rôles selon le type de compte ###
#################################################
# Learner Lab : création de rôles IAM interdite. On réutilise LabRole
# (approuvé pour ec2.amazonaws.com et s3.amazonaws.com) et LabInstanceProfile.
# Compte classique : rôles dédiés au moindre privilège, définis plus bas.

data "aws_iam_role" "lab" {
  count = var.learner_lab ? 1 : 0
  name  = "LabRole"
}

data "aws_iam_instance_profile" "lab" {
  count = var.learner_lab ? 1 : 0
  name  = "LabInstanceProfile"
}

locals {
  ec2_instance_profile = var.learner_lab ? data.aws_iam_instance_profile.lab[0].name : aws_iam_instance_profile.ec2_ssm[0].name
  replication_role_arn = var.learner_lab ? data.aws_iam_role.lab[0].arn : aws_iam_role.replication[0].arn
}

#################################################
##### Rôle du serveur web (accès par SSM)     ###
#################################################
# Remplace le rôle « esgi_EC2_Role » du squelette, qui n'existe que sur le
# compte de l'école. Accès à l'instance par Session Manager, sans SSH.

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_ssm" {
  count = var.learner_lab ? 0 : 1

  name               = "role-ec2-ssm-${local.name}"
  description        = "Serveur web du TP 5 : agent SSM uniquement"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ec2_ssm_core" {
  count = var.learner_lab ? 0 : 1

  role       = aws_iam_role.ec2_ssm[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# L'instance attend le nom d'un profil d'instance, pas celui du rôle.
resource "aws_iam_instance_profile" "ec2_ssm" {
  count = var.learner_lab ? 0 : 1

  name = "profile-ec2-ssm-${local.name}"
  role = aws_iam_role.ec2_ssm[0].name
}

#################################################
##### Rôle de réplication S3 (moindre privilège)#
#################################################

data "aws_iam_policy_document" "replication_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"]
    }

    # Seul S3 agissant pour ce compte peut endosser le rôle.
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    # ... et seulement pour le bucket source des logs.
    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = ["arn:aws:s3:::${local.logs_bucket_name}"]
    }
  }
}

resource "aws_iam_role" "replication" {
  count = var.learner_lab ? 0 : 1

  name               = "role-s3-replication-${local.name}"
  description        = "Replication des access logs de l'ALB vers la region de secours"
  assume_role_policy = data.aws_iam_policy_document.replication_assume.json
}

data "aws_iam_policy_document" "replication" {
  # Lire la configuration de réplication et lister le bucket source.
  statement {
    sid       = "LectureBucketSource"
    effect    = "Allow"
    actions   = ["s3:GetReplicationConfiguration", "s3:ListBucket"]
    resources = ["arn:aws:s3:::${local.logs_bucket_name}"]
  }

  # Lire les versions des objets à répliquer, limité au préfixe des logs.
  statement {
    sid    = "LectureObjetsSource"
    effect = "Allow"
    actions = [
      "s3:GetObjectVersionForReplication",
      "s3:GetObjectVersionAcl",
      "s3:GetObjectVersionTagging",
    ]
    resources = ["arn:aws:s3:::${local.logs_bucket_name}/${var.alb_logs_prefix}/*"]
  }

  # Écrire les répliques. Pas de ReplicateDelete : les suppressions ne sont
  # pas répliquées. Pas de droit KMS : chiffrement SSE-S3.
  statement {
    sid       = "EcritureReplique"
    effect    = "Allow"
    actions   = ["s3:ReplicateObject", "s3:ReplicateTags"]
    resources = ["arn:aws:s3:::${local.replica_bucket_name}/${var.alb_logs_prefix}/*"]
  }
}

resource "aws_iam_role_policy" "replication" {
  count = var.learner_lab ? 0 : 1

  name   = "policy-s3-replication-${local.name}"
  role   = aws_iam_role.replication[0].id
  policy = data.aws_iam_policy_document.replication.json
}
