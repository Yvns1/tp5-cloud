#################################################
##### Web Server instance configuration       ###
#################################################

resource "aws_instance" "web" {
  ami                         = data.aws_ami.web_server.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.web.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_ssm.name
  associate_public_ip_address = true

  # Remplace data "template_file" du squelette (fournisseur obsolète).
  user_data = templatefile("${path.module}/userdata/bootstrap.sh", {
    name_instance = "web-esgi-${var.env}"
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

  tags = { Name = "web-esgi-${var.env}" }

  # Le user data ne s'exécute qu'une fois : Internet doit être joignable
  # (route, association du sous-réseau, règles de sortie) avant le démarrage.
  depends_on = [
    aws_route.internet,
    aws_route_table_association.public,
    aws_vpc_security_group_egress_rule.web_https,
    aws_vpc_security_group_egress_rule.web_http,
  ]
}
