variable "prefix" {
  description = "Variant resource_prefix: every resource name starts with it."
  type        = string
  default     = "dv-azamat-zautbek-1144"
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "Variant vpc_cidr."
  type        = string
  default     = "10.16.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Public subnet: ingress node (k3s server) and the NAT gateway."
  type        = string
  default     = "10.16.1.0/24"
}

variable "private_subnet_cidr" {
  description = "Private subnet: k3s agent node that runs PostgreSQL and ClickHouse. No public IPs."
  type        = string
  default     = "10.16.2.0/24"
}

variable "server_instance_type" {
  description = "k3s server (control plane + ingress + monitoring)."
  type        = string
  default     = "t3.medium"
}

variable "agent_instance_type" {
  description = "k3s agent (app replicas + databases)."
  type        = string
  default     = "t3.medium"
}

variable "k3s_version" {
  description = "k3s release installed on both nodes."
  type        = string
  default     = "v1.33.5+k3s1"
}

variable "github_repo" {
  description = "owner/name of the GitHub repository allowed to assume the CI role through OIDC."
  type        = string
  default     = "azamatzautbek/dv-azamat-zautbek-1144-campus-platform"
}

variable "backup_retention_days" {
  description = "Variant backup_retention_days: lifecycle expiration on the backup bucket."
  type        = number
  default     = 14
}

variable "budget_email" {
  description = "Email for the monthly budget alert. Empty = no budget resource."
  type        = string
  default     = ""
}

variable "budget_limit_usd" {
  description = "Monthly budget limit in USD."
  type        = number
  default     = 20
}

variable "secret_names" {
  description = "Secrets Manager placeholders (values are set outside Terraform by ops/secrets-init.sh)."
  type        = list(string)
  default = [
    "db/superuser",
    "db/admin",
    "db/app_rw",
    "db/app_ro",
    "app/secret_key",
    "clickhouse/analytics",
    "grafana/admin",
  ]
}
