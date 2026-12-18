# Least privilege: from the internet only 80/443 on the ingress node. No SSH at all:
# operators use SSM Session Manager (instance role), so port 22 is closed everywhere.

resource "aws_security_group" "server" {
  name        = "${var.prefix}-sg-server"
  description = "k3s server / ingress node: HTTP(S) from the internet, cluster traffic from the VPC"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.prefix}-sg-server" }
}

resource "aws_vpc_security_group_ingress_rule" "server_http" {
  security_group_id = aws_security_group.server.id
  description       = "HTTP to Traefik ingress"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "server_https" {
  security_group_id = aws_security_group.server.id
  description       = "HTTPS to Traefik ingress"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "server_from_vpc" {
  security_group_id = aws_security_group.server.id
  description       = "k3s API 6443, kubelet 10250, flannel VXLAN 8472/udp from the cluster nodes"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_egress_rule" "server_all" {
  security_group_id = aws_security_group.server.id
  description       = "Outbound: image pulls, ECR, S3, Secrets Manager, SSM"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_security_group" "agent" {
  name        = "${var.prefix}-sg-agent"
  description = "k3s agent in the private subnet: only cluster traffic from inside the VPC"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.prefix}-sg-agent" }
}

resource "aws_vpc_security_group_ingress_rule" "agent_from_vpc" {
  security_group_id = aws_security_group.agent.id
  description       = "Cluster traffic (kubelet, flannel, pod-to-pod) from the VPC only"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_egress_rule" "agent_all" {
  security_group_id = aws_security_group.agent.id
  description       = "Outbound through the NAT gateway"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
