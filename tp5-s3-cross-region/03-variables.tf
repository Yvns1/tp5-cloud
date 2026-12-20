############################
##### Account variables ####
############################

variable "aws_region" {
  type        = string
  description = "Région principale (serveur web, ALB, bucket des logs source)"
}

variable "replica_region" {
  type        = string
  description = "Région de secours qui reçoit la réplique des logs"

  validation {
    condition     = length(var.replica_region) > 0
    error_message = "replica_region doit être renseignée."
  }
}

variable "learner_lab" {
  type        = bool
  description = "true : compte AWS Academy Learner Lab (création de rôles IAM interdite, on réutilise LabRole) ; false : compte classique, rôles dédiés au moindre privilège"
  default     = false
}

variable "env" {
  type        = string
  description = "Environnement où la stack est déployée"
}

############################
##### Réseau / serveur #####
############################

variable "vpc_cidr" {
  type        = string
  description = "Plage d'adresses du VPC"
  default     = "10.7.0.0/16"
}

variable "instance_type" {
  type        = string
  description = "Type de l'instance du serveur web"
  default     = "t3.micro"
}

############################
##### Logs de l'ALB ########
############################

variable "alb_logs_prefix" {
  type        = string
  description = "Préfixe des access logs de l'ALB dans le bucket (sans / au début ni à la fin)"
  default     = "alb-logs"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*(/[a-z0-9-]+)*$", var.alb_logs_prefix)) && !strcontains(lower(var.alb_logs_prefix), "awslogs")
    error_message = "alb_logs_prefix : minuscules, chiffres, - et / internes seulement, sans / au début ni à la fin, sans « AWSLogs » (réservé par l'ALB)."
  }
}

############################
#####   Tags values   ######
############################

variable "tags_override" {
  description = "Variable intermédiaire pour surcharger les valeurs des tags"
  type        = map(string)
  default     = {}
}
