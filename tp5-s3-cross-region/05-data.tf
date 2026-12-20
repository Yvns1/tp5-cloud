##############################################################
# Sources de données : compte, AMI, zones, compte ELB régional
##############################################################

data "aws_caller_identity" "current" {}

# Dernière AMI Amazon Linux 2023 publiée par AWS (comme le squelette du cours).
data "aws_ami" "web_server" {
  most_recent = true
  owners      = ["137112412989"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-kernel-6.1-x86_64"]
  }
}

# Deux zones de disponibilité : l'ALB exige deux sous-réseaux dans deux zones.
data "aws_availability_zones" "available" {
  state = "available"
}

# Compte AWS du service Elastic Load Balancing de la région principale,
# autorisé à écrire les access logs dans le bucket source.
data "aws_elb_service_account" "main" {}
