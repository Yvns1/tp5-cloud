#################################################
##### Application Load Balancer + Target Group ##
#################################################

resource "aws_lb" "web" {
  name               = "alb-${local.name}"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  drop_invalid_header_fields = true
  enable_deletion_protection = false # le TP exige un destroy complet

  access_logs {
    bucket  = aws_s3_bucket.logs.id
    prefix  = var.alb_logs_prefix
    enabled = true
  }

  tags = { Name = "alb-${local.name}" }

  # À l'activation des logs, AWS écrit un fichier de test dans le bucket :
  # droits, chiffrement et réplication doivent déjà être en place.
  # Au destroy, l'ALB est supprimé en premier (plus aucun log n'arrive).
  depends_on = [
    aws_s3_bucket_policy.logs,
    aws_s3_bucket_public_access_block.logs,
    aws_s3_bucket_server_side_encryption_configuration.logs,
    aws_s3_bucket_ownership_controls.logs,
    aws_s3_bucket_replication_configuration.logs,
    aws_route.internet,
    aws_route_table_association.public,
  ]
}

resource "aws_lb_target_group" "web" {
  name     = "tg-${local.name}"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.vpc.id

  health_check {
    # Valeurs de l'énoncé du TP 5 (Task 2).
    protocol            = "HTTP"
    path                = "/index.html"
    matcher             = "200"
    interval            = 6
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 2
  }

  tags = { Name = "tg-${local.name}" }
}

# Enregistre les deux serveurs web (A et B) dans le Target Group.
resource "aws_lb_target_group_attachment" "web" {
  for_each = aws_instance.web

  target_group_arn = aws_lb_target_group.web.arn
  target_id        = each.value.id
  port             = 80
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.web.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}
