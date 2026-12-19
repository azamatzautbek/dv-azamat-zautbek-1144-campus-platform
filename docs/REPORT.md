# CSS4003 DevOps 2 — Final Project Report: "My Service in Production"

| | |
|---|---|
| Student | Zautbek Azamat (GitHub `azamatzautbek`), Narxoz University, Digital engineering, 4th year |
| Repository | https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform |
| Frozen at | tag `final` (commit named in the submission) |
| Service | **Canteen menu** — dishes with category and price (tenge), built on the course `campus-app` |
| Date | 2026-12-19 |

> **Important — honest status.** All code (app changes, CI/CD, security gates, Terraform for AWS,
> Kubernetes manifests, monitoring, logging, ops scripts, ADRs) is in the repository and validated in CI.
> The **personal AWS account could not be activated**: sign-up step 4/5 "Confirm your identity"
> (phone verification) always failed with *"Sorry, there was an error processing your request"*, also with
> country code Kazakhstan (+7); a case was opened with AWS Support. Therefore `terraform apply` was **not**
> run in AWS and the sections that need a live cloud (4, parts of 5–8, 12, 13, 15) contain the code and
> CI evidence but **no cloud screenshots**. As the FAQ allows, the orchestration demo was moved to a local
> **k3d** cluster (`docs/LOCAL-FALLBACK.md`). No evidence in this report is invented.

---

## 0. My variant

| Field | Value | Where it is applied |
|---|---|---|
| theme | Canteen menu | `APP_NAME`, menu fields `category`/`price`, `data/menu.yaml` |
| resource_prefix | `dv-azamat-zautbek-1144` | every Terraform resource, namespace, buckets, ECR repo, secret names |
| vpc_cidr | `10.16.0.0/16` | `infra/terraform/variables.tf` (subnets `10.16.1.0/24`, `10.16.2.0/24`) |
| db_engine | postgresql (self-hosted) | PostgreSQL 18.1 StatefulSet, `k8s/base/postgres.yaml` |
| clickhouse_required | yes | `k8s/base/clickhouse.yaml`, `CLICKHOUSE_URL`, Grafana panel |
| cluster | managed-k8s-if-credits | fallback `k3s-2-nodes` (ADR 0001); demo on k3d (FAQ) |
| logging_stack | loki-alloy | `logging/loki-values.yaml`, `logging/alloy-values.yaml` |
| password_min_length | 15 | app, `ops/check-password.sh`, CI gate, `passwordcheck.min_password_length=15` |
| password_require_symbol | yes | `PASSWORD_REQUIRE_SYMBOL=yes`, CI gate |
| hpa_cpu_target | 50 % | `k8s/base/app.yaml` HPA `averageUtilization: 50` |
| alert_error_rate_pct | 1 % | `monitoring/alerts.yaml` `CanteenHighErrorRate` |
| alert_p95_ms | 300 ms | `monitoring/alerts.yaml` `CanteenHighLatencyP95` |
| backup_cron_utc | `11 2 * * *` | `k8s/base/backup-cronjob.yaml` (`timeZone: Etc/UTC`) |
| backup_retention_days | 14 | S3 lifecycle in `infra/terraform/s3.tf`; `mc ilm` rule locally |

## 1. Architecture

Diagram (Mermaid source in `README.md` → *Architecture*):

```
Users --HTTP 80/443--> Elastic IP --> Traefik ingress (k3s server, PUBLIC subnet 10.16.1.0/24)
                                         |--> canteen pods (Deployment, >=2, HPA 50%)
k3s agent (PRIVATE subnet 10.16.2.0/24, no public IP):
   canteen pods, PostgreSQL 18 StatefulSet+PVC, ClickHouse, postgres-exporter, backup CronJob
Object storage: S3 files + S3 backups (14-day lifecycle)      Registry: ECR (immutable SHA/semver tags)
Secrets: AWS Secrets Manager -> External Secrets Operator (node role) -> K8s Secrets
Monitoring: Prometheus + Alertmanager + Grafana; Logging: Alloy -> Loki
CI/CD: GitHub Actions -> OIDC role -> ECR push + SSM Run Command (ops/deploy.sh)
```

Only Traefik is reachable from the internet (80/443); SSH is closed everywhere and operators/CD use
SSM. The databases run on the agent in the private subnet as ClusterIP services behind NetworkPolicies,
so there is no network path to them from outside. Nodes, pods and CI use roles (instance profile, OIDC);
no AWS keys exist anywhere. Secrets are kept in Secrets Manager and synced by ESO; images are tagged
with the git SHA and the semver tag, never `latest`.

## 2. Linux operations

| Script | Purpose | Notes |
|---|---|---|
| [`ops/backup.sh`](../ops/backup.sh) | `pg_dump -Fc` → `s3://dv-azamat-zautbek-1144-backups/postgres/` | usage, exit codes 0/1/2/3 |
| [`ops/restore.sh`](../ops/restore.sh) | newest (or given) dump → `pg_restore --clean`, re-applies grants, prints row count | `-y` for no prompt |
| [`ops/healthcheck.sh`](../ops/healthcheck.sh) | `/healthz`, `/readyz`, `db_up 1.0` | exit 1 if anything fails |
| [`ops/check-password.sh`](../ops/check-password.sh) | variant policy from stdin (no secret in argv/history) | used by CI and secret generation |

All use `set -euo pipefail`, print usage on wrong arguments and are checked by `shellcheck` in CI (job `test`).
Schedule: CronJob `postgres-backup`, `schedule: "11 2 * * *"`, `timeZone: Etc/UTC`, `concurrencyPolicy: Forbid`.
VM bootstrap: cloud-init templates [`server.sh.tftpl`](../infra/terraform/templates/server.sh.tftpl)
(k3s server, helm, repo clone, systemd **timer** refreshing the ECR pull secret every 6 h) and
[`agent.sh.tftpl`](../infra/terraform/templates/agent.sh.tftpl). README has a *Troubleshooting: the app is down* section.
*Recent CronJob runs in AWS: not available (account not activated).*

## 3. Git workflow

- `main` protected: PR required, **6 required status checks** (`test`, `gitleaks`, `pip-audit`, `iac-scan`,
  `image-scan`, `password-policy`), branch must be up to date, conversations resolved, rules apply to admins,
  **no force-push, no deletion**.
- Issue → branch → PR → squash merge with conventional commit titles. Closed/merged PRs: #2, #4, #6, #8,
  #10, #12, #14, #16, #18, #20, #21, #22 (**12 merged PRs**), each linked to an issue (`Closes #n`).
  *Limitation:* most PRs were merged on the same day (2026-12-19), so the "not all in one evening"
  criterion is not met.
- Releases: [`v0.1.0`](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/releases/tag/v0.1.0),
  [`v0.2.0`](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/releases/tag/v0.2.0),
  `v1.0.0` (final) and [`CHANGELOG.md`](../CHANGELOG.md) (Keep a Changelog + SemVer).
- gitleaks on the full history in every CI run (`fetch-depth: 0`): *"29 commits scanned … no leaks found"*
  ([run](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/actions/runs/50401659615/job/155505427928)).

## 4. Cloud and network (Terraform written, not applied — see status note)

VPC `10.16.0.0/16`; public subnet `10.16.1.0/24` (ingress node with Elastic IP, NAT gateway); private subnet
`10.16.2.0/24` (agent, no public IPs, egress through NAT). Code: [`network.tf`](../infra/terraform/network.tf),
[`security.tf`](../infra/terraform/security.tf).

| Rule | Source | Port | Why |
|---|---|---|---|
| server ingress HTTP | 0.0.0.0/0 | 80/tcp | Traefik ingress (public entry) |
| server ingress HTTPS | 0.0.0.0/0 | 443/tcp | Traefik ingress (public entry) |
| server ingress cluster | 10.16.0.0/16 | all | k3s API 6443, kubelet 10250, flannel 8472/udp from nodes only |
| agent ingress cluster | 10.16.0.0/16 | all | cluster traffic only; DB never reachable from outside |
| egress (both) | — | all | image pulls, ECR, S3, Secrets Manager, SSM (agent via NAT) |
| SSH | — | 22 closed | operators use SSM Session Manager |

DB not public: PostgreSQL/ClickHouse are ClusterIP services on the private node + NetworkPolicies
(`k8s/base/network-policies.yaml`). No keys on VMs: instance profile `dv-azamat-zautbek-1144-node-profile`,
IMDSv2 required (`http_tokens = "required"`, hop limit 2). *Identity check output and port-scan proof: not
available (no AWS account).*

## 5. Docker and registry

- [`Dockerfile`](../Dockerfile): multi-stage, non-root user `app` (uid 10001), `HEALTHCHECK`.
- CI `image-scan`: **size = 487 MB**, **user = app**
  ([run](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/actions/runs/50401659615/job/155505427905)), Trivy HIGH/CRITICAL = 0 (unfixed ignored).
- Registry: ECR `dv-azamat-zautbek-1144-canteen-menu`, `image_tag_mutability = IMMUTABLE`, scan on push;
  CD pushes `:<git-sha>`, release adds `:vX.Y.Z` ([`cd.yml`](../.github/workflows/cd.yml),
  [`release.yml`](../.github/workflows/release.yml)). *ECR listing: not available.* Locally the image is
  tagged with the git SHA and imported into k3d (`ops/local-deploy.sh`), never `latest`.

## 6. Orchestration

Manifests: [`k8s/base`](../k8s/base) (Kustomize), cloud overlay generated by `ops/deploy.sh`, local overlay
[`k8s/overlays/local`](../k8s/overlays/local).

- Deployment `canteen`: 2 replicas, requests 100m/160Mi, limits 500m/384Mi, liveness `/healthz`,
  readiness `/readyz`, `maxUnavailable: 0`, `maxSurge: 1`, `preStop: sleep 5`, topology spread over nodes,
  non-root, read-only root FS, all capabilities dropped. Service + Traefik Ingress, PDB `minAvailable: 1`.
- HPA `autoscaling/v2`, CPU **50 %**, 2–6 replicas; load generator `ops/load.sh` (prints non-2xx count).
- Rolling update / rollback: `ops/deploy.sh <tag>` / `ops/rollback.sh [tag]` (cloud),
  `ops/local-deploy.sh <tag>` + `kubectl rollout undo` (local); GitHub workflow `rollback.yml`.
- **Local demo result:** the k3d cluster was created with 3 nodes — `kubectl get nodes -L node-role`:

```
NAME                                  STATUS   ROLES                  AGE     VERSION        NODE-ROLE
k3d-dv-azamat-zautbek-1144-agent-0    Ready    <none>                 2m20s   v1.33.5+k3s1   private
k3d-dv-azamat-zautbek-1144-agent-1    Ready    <none>                 2m20s   v1.33.5+k3s1   worker
k3d-dv-azamat-zautbek-1144-server-0   Ready    control-plane,master   2m26s   v1.33.5+k3s1   public
```

  The next step (installing kube-prometheus-stack) failed because the Kubernetes API of the local cluster
  stopped answering (`client rate limiter Wait … would exceed context deadline`, then `Timeout` on
  `kubectl get pods`): the laptop gave Docker only 8 GB RAM, the C: drive was almost full and the machine
  went to sleep. *HPA before/after, node failure drill and zero-error rolling update outputs: not captured.*

## 7. Database

- PostgreSQL **18.1**, StatefulSet + 5 Gi PVC pinned to `node-role=private`, ClusterIP only.
- Roles ([`postgres.yaml`](../k8s/base/postgres.yaml) ConfigMap `postgres-init`): `admin` (owns schema/tables,
  DDL), `app_rw` (only SELECT/INSERT/UPDATE/DELETE + sequences, owns nothing), `app_ro` (SELECT only +
  `pg_monitor` for the exporter); `REVOKE ALL … FROM PUBLIC`; default privileges for future tables.
  Proof script [`ops/db-privilege-test.sh`](../ops/db-privilege-test.sh): expects app_ro INSERT → *permission
  denied*, app_rw DROP/CREATE → *must be owner / permission denied*, admin DDL → ok. *Output: not captured.*
- Password policy in the DB: `password_encryption=scram-sha-256`, `shared_preload_libraries=passwordcheck`,
  `passwordcheck.min_password_length=15`; the symbol rule is enforced by `ops/check-password.sh` before every
  `ALTER ROLE` (rotation, secret generation).
- Policy through the app: `POST /api/admin/check-password` uses `PASSWORD_MIN_LENGTH=15`,
  `PASSWORD_REQUIRE_SYMBOL=yes`; CI gate: *"password policy gate: OK (7 weak rejected, 3 strong accepted)"*
  ([run](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/actions/runs/50401659615/job/155505427437)).
- Backups: CronJob `11 2 * * *` UTC → S3 (MinIO locally); retention 14 days by lifecycle rule; restore:
  `ops/restore.sh -y latest` / `ops/local-restore.sh latest`. *Restore test output: not captured.*
- ClickHouse 25.3 StatefulSet; the app writes an event per write; Grafana panel *Menu events by action*
  runs `SELECT action, count() … FROM campus.events GROUP BY action`.

## 8. Secret management

- Where: AWS Secrets Manager `dv-azamat-zautbek-1144/{db/superuser,db/admin,db/app_rw,db/app_ro,app/secret_key,clickhouse/analytics,grafana/admin}`;
  Terraform creates placeholders only ([`secrets.tf`](../infra/terraform/secrets.tf)); values are generated and
  policy-checked by [`ops/secrets-init.sh`](../ops/secrets-init.sh).
- How they reach pods: ESO `ClusterSecretStore` with the node role → `ExternalSecret`s (refresh 1 min) →
  Secrets mounted as files (`SECRET_KEY_FILE`, `DB_PASSWORD_FILE`) or env vars.
- Rotation: [`ops/rotate-db-password.sh`](../ops/rotate-db-password.sh) (new value → Secrets Manager →
  `ALTER ROLE` → ESO force-sync → rolling restart → `/readyz`), local variant `ops/local-rotate.sh`.
- Nothing in git or images: gitleaks full history clean (section 3); `.env` ignored; `.dockerignore`; CI has
  no permission to read secrets at all. *Secrets Manager screenshot: not available.*

## 9. Security checks (CI gates)

| Gate | Tool | Workflow file | Blocking? |
|---|---|---|---|
| Secrets | gitleaks v8.24.3, full history | `.github/workflows/ci.yml` job `gitleaks` | yes (required check) |
| Image | Trivy image, HIGH/CRITICAL, ignore unfixed | `ci.yml` job `image-scan` | yes |
| Dependencies | pip-audit 2.9.0 `--strict` | `ci.yml` job `pip-audit` | yes |
| IaC | `terraform fmt/validate` + Trivy config (Terraform + K8s) | `ci.yml` job `iac-scan` | yes |
| Password policy | `ops/ci-password-policy.sh` (endpoint + script, 7 weak / 3 strong) | `ci.yml` job `password-policy` | yes |

**Blocked PR:** PR #18 added `PyYAML==5.3.1`; `pip-audit` (PYSEC-2021-142) and `image-scan` (Trivy,
CRITICAL CVE-2020-14343) failed, so it could not be merged
([pip-audit run](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/actions/runs/50379917036/job/155429451724),
[image-scan run](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/actions/runs/50379917036/job/155429451659)).
Fix commit: *bump PyYAML 5.3.1 → 6.0.2*, all checks green, merged.
Accepted exceptions with reasons: [`.trivyignore.yaml`](../.trivyignore.yaml) (VPC flow logs, AWS-managed
KMS key for S3, public ingress 80/443, ClickHouse writable root FS, two KSV-0109 false positives).

## 10. Monitoring

kube-prometheus-stack ([values](../monitoring/kube-prometheus-stack-values.yaml)); ServiceMonitors for the app
and postgres-exporter; dashboard JSON [`monitoring/dashboards/canteen.json`](../monitoring/dashboards/canteen.json)
(RED, HPA replicas, pod CPU/restarts, node CPU/memory, DB health, ClickHouse events, Loki logs).

| Alert | Expression (short) | Threshold |
|---|---|---|
| CanteenHighErrorRate | 5xx rate / all rate × 100 | **> 1 %** for 2 m |
| CanteenHighLatencyP95 | `histogram_quantile(0.95, …) × 1000` | **> 300 ms** for 5 m |
| CanteenPodRestarting | restarts in 15 m | > 2 |
| CanteenDatabaseDown | `pg_up == 0` or `db_up == 0` | 1 m |
| NodeDiskAlmostFull | root FS used | > 85 % |

Planned firing: `kubectl scale statefulset/postgres --replicas=0` → `CanteenDatabaseDown` (+ 5xx → error rate).
*Targets/dashboard/alert screenshots: not captured (monitoring stack install failed locally, section 6).*

## 11. Logging

Loki single binary, filesystem storage, **retention 7 days** (`retention_period: 168h`, compactor), Alloy
tails pods through the API, parses JSON, `level` as label, `request_id` as structured metadata (ADR 0002).
Query: `{namespace="dv-azamat-zautbek-1144", app="canteen"} | json | request_id="<id>"` (request with
`X-Request-Id: <id>`). *Result: not captured.*

## 12. CI/CD

| Workflow | Trigger | What |
|---|---|---|
| `ci.yml` | PR, push to main | lint, tests, shellcheck, 5 security gates |
| `cd.yml` | push to main | OIDC → build → push `:<sha>` → `ops/deploy.sh` via SSM (env `staging`) → smoke test |
| `release.yml` | tag `v*` | add semver tag to the tested image, GitHub Release from CHANGELOG, deploy to `prod` (**required reviewer**, no admin bypass) |
| `rollback.yml` | manual | rollout undo or redeploy a given tag (env `prod`) |

PR runs: every PR above. Release run for `v0.2.0`:
[run](https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform/actions/runs/50380663246)
(GitHub Release job ran; the AWS jobs are skipped because `AWS_ROLE_ARN` is not set — no account).
Cloud auth: GitHub OIDC → `dv-azamat-zautbek-1144-github-actions` (trust limited to this repo's main, `v*`
tags and environments), no stored keys (ADR 0005). *Deploy/approval runs against a cluster: not available.*

## 13. Infrastructure as code

Layout: `versions.tf` (S3 backend), `variables.tf`, `network.tf`, `security.tf`, `compute.tf` (+ cloud-init
templates), `iam.tf`, `github_oidc.tf`, `ecr.tf`, `s3.tf`, `secrets.tf`, `budget.tf`, `outputs.tf`;
[`infra/terraform/README.md`](../infra/terraform/README.md) lists variables and outputs. State: S3 bucket created
by `ops/tf-state-bootstrap.sh`, `use_lockfile = true`, never in git. Every PR runs `terraform fmt -check`,
`terraform init -backend=false`, `terraform validate` and Trivy config. *Clean plan, destroy → apply from
zero: not run (no AWS account).*

## 14. Decisions (ADRs)

| # | Decision | Alternatives considered | Why |
|---|---|---|---|
| [0001](adr/0001-k3s-two-nodes-instead-of-eks.md) | k3s on 2 EC2 VMs | EKS, single-node k3s | ~3× cheaper, fast destroy/apply, DB node without public IP |
| [0002](adr/0002-logging-loki-alloy.md) | Loki + Alloy, 7-day retention | Fluent Bit → CloudWatch, ELK | variant, one Grafana UI, small footprint |
| [0003](adr/0003-secrets-external-secrets-operator.md) | Secrets Manager → ESO | Sealed Secrets/SOPS, CSI driver, CI sync | nothing in git/state/CI, simple rotation |
| [0004](adr/0004-backup-strategy.md) | pg_dump CronJob → S3, lifecycle 14 d | pgBackRest/PITR, EBS snapshots | simple logical backups, retention enforced by S3 |
| [0005](adr/0005-ci-auth-oidc-and-deploy-via-ssm.md) | GitHub OIDC + SSM Run Command | open 6443 to runners, self-hosted runner | short-lived creds, no public API/SSH |

## 15. Cost and teardown

Estimate in [`docs/cost.md`](cost.md): ≈ **$109/month** on demand, ≈ **$3.6 per demo day**
(2× t3.medium, NAT gateway, 2 public IPv4, EBS, Secrets Manager, ECR/S3 cents); budget alert at 50 % / 100 %
of $20. *Pricing Calculator link and `terraform destroy` output: not available — nothing was created in AWS,
so there is nothing to destroy.* Local teardown: `k3d cluster delete dv-azamat-zautbek-1144`.

## 16. Reflection

**Hardest problem:** getting a cloud at all. The personal AWS account stayed in "Complete your account
setup" because phone verification failed on AWS's side; the console redirected every service page to the
sign-up page. I moved the demo to a local k3d cluster with the same manifests (MinIO for S3, local secret
script for ESO), and fixed two Windows-specific issues on the way (kubeconfig pointing at a stale
`host.docker.internal` IP, Git Bash paths for `helm.exe`/`docker build`). The local cluster came up with 3
nodes, but the laptop (8 GB for Docker, almost full disk) could not run the monitoring stack.

**Next steps with more time:** finish AWS activation (or use AWS Academy Learner Lab), run
`terraform apply` → `ops/secrets-init.sh` → `ops/platform-install.sh` → `cd` workflow, and capture the
drills (HPA, node failure, zero-error rolling update, rollback, restore, rotation, alert firing, request_id
query, destroy/apply). Spread the PRs over several days. Add TLS with cert-manager and Let's Encrypt,
WAL archiving for a better RPO, and Loki on S3 storage.
