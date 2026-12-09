resource "aws_security_group" "alb" {
  name        = "${var.prefix}-alb"
  description = "Internet to ALB on 80/443 only"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.prefix}-alb" }
}

resource "aws_security_group" "nodes" {
  name        = "${var.prefix}-k3s-nodes"
  description = "k3s server and agents in the app subnets"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.prefix}-k3s-nodes" }
}

resource "aws_security_group" "db" {
  name        = "${var.prefix}-db"
  description = "PostgreSQL and ClickHouse in the db subnets"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.prefix}-db" }
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from the internet"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from the internet, redirected to HTTPS"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_nodes" {
  security_group_id            = aws_security_group.alb.id
  description                  = "ALB to Traefik NodePort"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "tcp"
  from_port                    = var.nodeport_http
  to_port                      = var.nodeport_http
}

resource "aws_vpc_security_group_ingress_rule" "nodes_from_alb" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "Traefik NodePort from the ALB only"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = var.nodeport_http
  to_port                      = var.nodeport_http
}

resource "aws_vpc_security_group_ingress_rule" "nodes_from_nodes" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "k3s cluster traffic between nodes: API 6443, kubelet 10250, flannel VXLAN 8472, NodePorts"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "-1"
}

resource "aws_vpc_security_group_egress_rule" "nodes_all" {
  security_group_id = aws_security_group.nodes.id
  description       = "Egress through NAT: ECR, S3, SSM, CloudWatch, k3s install"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "db_postgres_from_nodes" {
  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from the app tier only"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_ingress_rule" "db_clickhouse_from_nodes" {
  security_group_id            = aws_security_group.db.id
  description                  = "ClickHouse HTTP from the app tier only"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "tcp"
  from_port                    = 8123
  to_port                      = 8123
}

resource "aws_vpc_security_group_ingress_rule" "db_replication" {
  security_group_id            = aws_security_group.db.id
  description                  = "Streaming replication between primary and replica"
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_egress_rule" "db_all" {
  security_group_id = aws_security_group.db.id
  description       = "Egress through NAT: apt, S3 backups, SSM, CloudWatch"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
