##############################################################
# Sources de données : compte, AMI, zones, compte ELB régional
##############################################################

data "aws_caller_identity" "current" {}

# AMI Amazon Linux 2023 standard (agent SSM inclus), noyau 6.1 comme le squelette.
# Le paramètre public d'AWS évite de tomber sur une image « minimal » ou « ecs ».
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-6.1-x86_64"
}

# Deux zones de disponibilité : l'ALB exige deux sous-réseaux dans deux zones.
data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

# Compte AWS du service Elastic Load Balancing de la région principale,
# autorisé à écrire les access logs dans le bucket source.
data "aws_elb_service_account" "main" {}
