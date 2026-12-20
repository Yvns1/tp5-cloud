output "account_id" {
  description = "Compte AWS utilisé pour le déploiement"
  value       = local.account_id
}

output "regions" {
  description = "Région principale et région de la réplique"
  value = {
    principale = var.aws_region
    replique   = var.replica_region
  }
}

output "vpc_id" {
  description = "Identifiant du VPC"
  value       = aws_vpc.vpc.id
}

output "public_subnet_ids" {
  description = "Sous-réseaux publics (deux zones)"
  value       = aws_subnet.public[*].id
}

output "replication_role_arn" {
  description = "Rôle IAM utilisé par S3 pour la réplication"
  value       = aws_iam_role.replication.arn
}

output "web_instance_id" {
  description = "Instance du serveur web (session SSM : aws ssm start-session --target <id>)"
  value       = aws_instance.web.id
}

output "logs_bucket" {
  description = "Bucket source des access logs (région principale)"
  value       = aws_s3_bucket.logs.id
}

output "replica_bucket" {
  description = "Bucket réplique (région de secours)"
  value       = aws_s3_bucket.replica.id
}

output "alb_url" {
  description = "Adresse publique du service (à tester avec curl)"
  value       = "http://${aws_lb.web.dns_name}"
}
