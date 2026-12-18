# Terraform — AWS platform (dv-azamat-zautbek-1144)

Creates: VPC `10.16.0.0/16` (public `10.16.1.0/24`, private `10.16.2.0/24`), IGW, NAT gateway,
security groups (only 80/443 public, no SSH), 2 EC2 VMs for k3s (server in the public subnet with an
Elastic IP, agent in the private subnet), instance profile, ECR (immutable tags, scan on push),
S3 buckets (backups with a 14-day lifecycle, files), Secrets Manager placeholders, GitHub OIDC role,
optional monthly budget.

```bash
../../ops/tf-state-bootstrap.sh            # once: S3 state bucket + backend.hcl
terraform init -backend-config=backend.hcl
terraform apply                            # ~5 min
terraform plan                             # must say: No changes
terraform destroy                          # at the end
```

| Variable | Default | Meaning |
|---|---|---|
| `prefix` | `dv-azamat-zautbek-1144` | variant resource_prefix |
| `region` | `us-east-1` | AWS region |
| `vpc_cidr` | `10.16.0.0/16` | variant vpc_cidr |
| `public_subnet_cidr` / `private_subnet_cidr` | `10.16.1.0/24` / `10.16.2.0/24` | subnets |
| `server_instance_type` / `agent_instance_type` | `t3.medium` | k3s node sizes |
| `k3s_version` | `v1.33.5+k3s1` | k3s release |
| `github_repo` | this repo | allowed in the OIDC trust policy |
| `backup_retention_days` | `14` | variant retention, S3 lifecycle |
| `budget_email`, `budget_limit_usd` | `""`, `20` | budget alert |
| `secret_names` | 7 names | Secrets Manager placeholders |

Outputs: `app_url`, `grafana_url`, `ingress_ip`, `server_instance_id`, `agent_instance_id`,
`agent_private_ip`, `ecr_repository_url`, `backup_bucket`, `files_bucket`, `github_actions_role_arn`, `vpc_id`.
State lives in S3 (`backend.hcl`), never in git (`*.tfstate`, `*.tfvars`, `backend.hcl` are ignored).
