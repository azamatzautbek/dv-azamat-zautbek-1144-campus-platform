# Changelog

All notable changes to this project. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
versions: [Semantic Versioning](https://semver.org/). Images in ECR carry both the git SHA and the semver tag.

## [Unreleased]

## [1.0.0] - 2026-12-19

### Added
- Local k3d fallback (`k8s/overlays/local`, MinIO, `ops/local-*.sh`) because the AWS account could not
  be activated (phone verification error); fixes for Docker Desktop on Windows.
- Final report `docs/REPORT.md` (honest status: Terraform not applied in AWS).

## [0.2.0] - 2026-12-19

### Added
- Terraform for the AWS platform: VPC 10.16.0.0/16 with public/private subnets, NAT, security
  groups (80/443 only, no SSH), k3s VMs with cloud-init, instance role, ECR, S3 buckets with a
  14-day backup lifecycle, Secrets Manager placeholders, GitHub OIDC role, budget.
- Kubernetes manifests: app Deployment (2+ replicas, probes, limits), Service, Ingress, HPA (CPU 50%),
  PostgreSQL 18 StatefulSet with roles and password policy, ClickHouse, External Secrets, backup CronJob
  (11 2 * * * UTC), NetworkPolicies.
- Monitoring (kube-prometheus-stack, RED dashboard, 5 alert rules) and logging (Loki + Alloy, 7 days).
- CD on main (SHA tag), release on tags behind the `prod` approval, rollback workflow.

## [0.1.0] - 2026-12-19

### Added
- Canteen menu theme: menu items with `category` and `price` (tenge).
- Variant password policy: minimum 15 characters, symbol required.
- Ops scripts: backup, restore, healthcheck, password check (`set -euo pipefail`).
- CI security gates: gitleaks (full history), Trivy image and config, pip-audit, password policy job.
