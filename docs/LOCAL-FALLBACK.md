# Local fallback: the platform on k3d (Docker Desktop)

**Why:** the personal AWS account could not be activated on 2026-12-19 — step 4/5 "Confirm your
identity" (phone verification) always returned *"Sorry, there was an error processing your request"*
(also with country code Kazakhstan +7); a case was opened with AWS Support. The assignment FAQ allows
a local `kind`/`k3d` cluster for the orchestration demo. The Terraform for AWS (`infra/terraform`) is
complete and validated in CI (`terraform validate` + `trivy config`), and runs unchanged once an account
is available (`README.md` → Deploy from zero).

| Cloud component | Local stand-in | Same as cloud |
|---|---|---|
| 2 EC2 VMs + k3s | k3d: 1 server + 2 agents (Docker containers), k3s `v1.33.5` | node labels `node-role=public/private`, same manifests |
| ECR (SHA + semver tags) | image built per git SHA/tag and imported into k3d | never `:latest` |
| S3 buckets + 14-day lifecycle | SeaweedFS (S3 API; MinIO images are no longer published), lifecycle rule tried via S3 API | backup CronJob unchanged, only `AWS_ENDPOINT_URL` |
| Secrets Manager + ESO | `ops/local-secrets.sh` creates the same Secrets (policy-checked) | app/DB read the same Secret keys |
| SSM / OIDC CD | `ops/local-deploy.sh <sha or tag>` | same rolling update, rollback |

Everything else is identical to the cloud design: Deployment/Service/Ingress/HPA/PDB, PostgreSQL 18 with
roles and `passwordcheck`, ClickHouse, NetworkPolicies, kube-prometheus-stack + dashboard + alerts,
Loki + Alloy.

```bash
# Git Bash on Windows (Docker Desktop running; winget install k3d.k3d Helm.Helm)
ops/local-up.sh                         # cluster + secrets + monitoring + logging + DB + app
ops/healthcheck.sh http://localhost:8080
ops/local-deploy.sh v0.2.0              # deploy a tag; ops/local-deploy.sh = current SHA
kubectl -n dv-azamat-zautbek-1144 rollout undo deployment/canteen   # rollback
kubectl create job -n dv-azamat-zautbek-1144 --from=cronjob/postgres-backup manual-backup
ops/local-restore.sh latest
ops/local-rotate.sh
ops/db-privilege-test.sh
ops/load.sh http://localhost:8080 120 40   # HPA demo
k3d cluster delete dv-azamat-zautbek-1144  # teardown
```
