# Cost estimate (us-east-1, on-demand, December 2026 prices)

| Resource | Qty | Price | Per month (730 h) | For one demo day (24 h) |
|---|---|---|---|---|
| EC2 t3.medium (k3s server, agent) | 2 | $0.0416/h | $60.74 | $2.00 |
| EBS gp3 30 GB (root volumes) | 60 GB | $0.08/GB-month | $4.80 | $0.16 |
| NAT gateway | 1 | $0.045/h + $0.045/GB | $32.85 + data | $1.08 |
| Public IPv4 (EIP ingress + NAT EIP) | 2 | $0.005/h | $7.30 | $0.24 |
| ECR storage (~0.2 GB) | | $0.10/GB-month | $0.02 | ~0 |
| S3 (backups + files + state, < 1 GB) | | $0.023/GB-month | $0.03 | ~0 |
| Secrets Manager | 7 secrets | $0.40/secret-month | $2.80 | $0.09 |
| **Total** | | | **≈ $109/month** | **≈ $3.6/day** |

Pricing Calculator estimate: <add the saved AWS Pricing Calculator link here>.

The platform runs only for the demo and the defence, then `terraform destroy` removes everything
(see the teardown output in the report). A monthly budget with alerts at 50% (actual) and 100%
(forecast) of $20 is created when `budget_email` is set.

**What is destroyed at the end:** VPC, subnets, NAT gateway, both EIPs, both EC2 instances and volumes,
ECR repository (force delete), S3 buckets (force destroy), Secrets Manager secrets (no recovery window),
IAM roles/instance profile/OIDC provider. Only the Terraform state bucket remains (cents per month).
