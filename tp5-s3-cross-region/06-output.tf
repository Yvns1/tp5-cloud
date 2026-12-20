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
