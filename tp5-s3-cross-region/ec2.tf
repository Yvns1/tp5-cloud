#################################################
##### Web Server instance configuration       ###
#################################################

# Deux serveurs comme dans l'énoncé (Task 1), un par zone de disponibilité.
locals {
  web_servers = {
    A = 0
    B = 1
  }
}

resource "aws_instance" "web" {
  for_each = local.web_servers

  ami                         = nonsensitive(data.aws_ssm_parameter.al2023.value)
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public[each.value].id
  vpc_security_group_ids      = [aws_security_group.web.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_ssm.name
  associate_public_ip_address = true

  # Remplace data "template_file" du squelette (fournisseur obsolète).
  user_data = templatefile("${path.module}/userdata/bootstrap.sh", {
    name_instance = "web-esgi-${lower(each.key)}-${var.env}"
    server_name   = each.key
  })
  user_data_replace_on_change = true

  # IMDSv2 obligatoire (protège les identifiants du rôle contre le SSRF).
  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
  }

  tags = { Name = "Group5WebServer${each.key}" }

  # Le user data ne s'exécute qu'une fois : Internet doit être joignable
  # (route, association du sous-réseau, règles de sortie) avant le démarrage.
  depends_on = [
    aws_route.internet,
    aws_route_table_association.public,
    aws_vpc_security_group_egress_rule.web_https,
    aws_iam_role_policy_attachment.ec2_ssm_core,
  ]
}
