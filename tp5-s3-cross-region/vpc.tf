#################################################
##### VPC, sous-réseaux publics et routage    ###
#################################################

resource "aws_vpc" "vpc" {
  cidr_block           = var.vpc_cidr
  instance_tenancy     = "default"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "vpc-${local.name}" }
}

# Deux sous-réseaux publics dans deux zones différentes : exigence de l'ALB.
resource "aws_subnet" "public" {
  count = 2

  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index + 1)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true

  tags = { Name = "subnet-public-${count.index + 1}-${local.name}" }
}

resource "aws_internet_gateway" "gw" {
  vpc_id = aws_vpc.vpc.id

  tags = { Name = "gateway-${local.name}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.vpc.id

  tags = { Name = "route-table-public-${local.name}" }
}

# Route séparée : les ressources qui ont besoin d'Internet peuvent en dépendre.
resource "aws_route" "internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.gw.id
}

resource "aws_route_table_association" "public" {
  count = 2

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

#################################################
##### Groupes de sécurité (ALB et serveur web) ##
#################################################
# Groupes créés sans règle intégrée, règles en ressources séparées :
# l'ALB et le serveur se référencent mutuellement sans créer de cycle.

resource "aws_security_group" "alb" {
  name        = "sg-alb-${local.name}"
  description = "ALB : HTTP depuis Internet, sortie vers le serveur web uniquement"
  vpc_id      = aws_vpc.vpc.id

  tags = { Name = "sg-alb-${local.name}" }
}

resource "aws_security_group" "web" {
  name        = "sg-web-${local.name}"
  description = "Serveur web : HTTP depuis le seul ALB, pas de SSH (acces par SSM)"
  vpc_id      = aws_vpc.vpc.id

  tags = { Name = "sg-web-${local.name}" }
}

# --- ALB ---
resource "aws_vpc_security_group_ingress_rule" "alb_http_internet" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP depuis Internet (service public du TP)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_web" {
  security_group_id            = aws_security_group.alb.id
  description                  = "HTTP vers le serveur web"
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

# --- Serveur web ---
resource "aws_vpc_security_group_ingress_rule" "web_from_alb" {
  security_group_id            = aws_security_group.web.id
  description                  = "HTTP depuis le seul ALB"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "web_https" {
  security_group_id = aws_security_group.web.id
  description       = "HTTPS sortant : SSM et depots de paquets"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "web_http" {
  security_group_id = aws_security_group.web.id
  description       = "HTTP sortant : depots de paquets"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}
