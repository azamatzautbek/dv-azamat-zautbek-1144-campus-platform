output "ingress_ip" {
  description = "Elastic IP of the ingress node (Traefik). The app is at http://<ip>/"
  value       = aws_eip.server.public_ip
}

output "app_url" {
  description = "Canteen menu URL."
  value       = "http://${aws_eip.server.public_ip}/"
}

output "grafana_url" {
  description = "Grafana through the ingress (nip.io wildcard DNS)."
  value       = "http://grafana.${aws_eip.server.public_ip}.nip.io/"
}

output "server_instance_id" {
  description = "k3s server instance (use with aws ssm start-session / send-command)."
  value       = aws_instance.server.id
}

output "agent_instance_id" {
  description = "k3s agent instance in the private subnet."
  value       = aws_instance.agent.id
}

output "agent_private_ip" {
  description = "Private IP of the agent node (no public IP)."
  value       = aws_instance.agent.private_ip
}

output "ecr_repository_url" {
  description = "ECR repository for the app image."
  value       = aws_ecr_repository.app.repository_url
}

output "backup_bucket" {
  description = "S3 bucket for PostgreSQL backups (lifecycle: expire after backup_retention_days)."
  value       = aws_s3_bucket.backups.bucket
}

output "files_bucket" {
  description = "S3 bucket for menu item attachments."
  value       = aws_s3_bucket.files.bucket
}

output "github_actions_role_arn" {
  description = "Role assumed by GitHub Actions through OIDC (set as repo variable AWS_ROLE_ARN)."
  value       = aws_iam_role.github_actions.arn
}

output "vpc_id" {
  description = "VPC id (CIDR = variant vpc_cidr)."
  value       = aws_vpc.main.id
}
