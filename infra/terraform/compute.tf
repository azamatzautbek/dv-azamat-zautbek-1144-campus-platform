# Ubuntu 24.04 LTS (includes the SSM agent), resolved from Canonical's public SSM parameter.
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "random_password" "k3s_token" {
  length  = 48
  special = false
}

locals {
  ecr_registry = split("/", aws_ecr_repository.app.repository_url)[0]
}

resource "aws_instance" "server" {
  ami                    = data.aws_ssm_parameter.ubuntu.value
  instance_type          = var.server_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.server.id]
  iam_instance_profile   = aws_iam_instance_profile.node.name

  user_data_replace_on_change = true
  user_data = templatefile("${path.module}/templates/server.sh.tftpl", {
    k3s_version  = var.k3s_version
    k3s_token    = random_password.k3s_token.result
    prefix       = var.prefix
    region       = var.region
    repo_url     = "https://github.com/${var.github_repo}.git"
    ecr_registry = local.ecr_registry
  })

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # pods (ESO, backup job) can use the instance role
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = { Name = "${var.prefix}-k3s-server", Role = "k3s-server" }
}

resource "aws_eip" "server" {
  domain   = "vpc"
  instance = aws_instance.server.id
  tags     = { Name = "${var.prefix}-ingress-eip" }
}

resource "aws_instance" "agent" {
  ami                         = data.aws_ssm_parameter.ubuntu.value
  instance_type               = var.agent_instance_type
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.agent.id]
  iam_instance_profile        = aws_iam_instance_profile.node.name
  associate_public_ip_address = false

  user_data_replace_on_change = true
  user_data = templatefile("${path.module}/templates/agent.sh.tftpl", {
    k3s_version = var.k3s_version
    k3s_token   = random_password.k3s_token.result
    server_ip   = aws_instance.server.private_ip
    prefix      = var.prefix
  })

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = { Name = "${var.prefix}-k3s-agent", Role = "k3s-agent" }

  depends_on = [aws_nat_gateway.main, aws_route_table_association.private]
}
