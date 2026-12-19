# Canteen menu — dv-azamat-zautbek-1144-campus-platform

CSS4003 DevOps 2 final project "My Service in Production" — Zautbek Azamat, Narxoz University.
A canteen menu service (dishes with category and price in tenge) built on the course `campus-app`
template, and the production platform around it.

## Variant

| Field | Value |
|---|---|
| theme | Canteen menu |
| resource_prefix | `dv-azamat-zautbek-1144` |
| vpc_cidr | `10.16.0.0/16` |
| db_engine | postgresql (self-hosted) |
| clickhouse_required | yes |
| cluster | managed-k8s-if-credits |
| logging_stack | loki-alloy |
| password_min_length | 15 |
| password_require_symbol | yes |
| hpa_cpu_target | 50 % |
| alert_error_rate_pct | 1 % |
| alert_p95_ms | 300 ms |
| backup_cron_utc | `11 2 * * *` |
| backup_retention_days | 14 |

## Menu item API

`POST /api/items` takes `{"title": "Beshbarmak", "description": "...", "category": "main", "price": 1800}`.
`category` is one of breakfast, soup, main, salad, drink, dessert; `price` is in tenge.

## Architecture

```mermaid
flowchart LR
  user([Users / browser]) -->|HTTP 80/443| eip[Elastic IP]
  subgraph aws[AWS us-east-1 - VPC 10.16.0.0/16]
    subgraph pub[Public subnet 10.16.1.0/24]
      eip --> traefik[Traefik ingress]
      subgraph server[EC2 k3s server - node-role=public]
        traefik --> app1[canteen pod]
        prom[Prometheus + Alertmanager]
        graf[Grafana]
        loki[Loki] --- alloy[Alloy]
        eso[External Secrets Operator]
      end
      nat[NAT gateway]
    end
    subgraph priv[Private subnet 10.16.2.0/24 - no public IPs]
      subgraph agent[EC2 k3s agent - node-role=private]
        app2[canteen pod]
        pg[(PostgreSQL 18 StatefulSet + PVC)]
        ch[(ClickHouse StatefulSet)]
        exp[postgres-exporter]
        cron[backup CronJob 11 2 * * * UTC]
      end
    end
    agent -->|egress| nat
  end
  traefik --> app2
  app1 & app2 --> pg
  app1 & app2 -->|events| ch
  app1 & app2 -->|attachments| s3f[(S3 files)]
  cron -->|pg_dump| s3b[(S3 backups, expire 14d)]
  eso -->|instance role| sm[(Secrets Manager)]
  server & agent -->|pull| ecr[(ECR)]
  gha[GitHub Actions] -->|OIDC| iam[IAM role] -->|ECR push + SSM Run Command| ecr
  iam -.->|ops/deploy.sh| server
  graf --> prom & loki & ch
```

Only Traefik (80/443) is reachable from the internet. There is no SSH: operators and CD reach the
server through SSM. PostgreSQL and ClickHouse run on the agent in the private subnet, as ClusterIP
services behind NetworkPolicies. Nodes, pods and CI use roles (instance profile, OIDC) — no AWS keys anywhere.

| Part | Where |
|---|---|
| Terraform (network, VMs, ECR, S3, secrets, OIDC, budget) | [`infra/terraform`](infra/terraform) |
| Kubernetes manifests (Kustomize) | [`k8s/base`](k8s/base), [`k8s/cluster`](k8s/cluster) |
| Monitoring: values, alerts, dashboard JSON | [`monitoring`](monitoring) |
| Logging: Loki + Alloy values | [`logging`](logging) |
| CI / CD / release / rollback | [`.github/workflows`](.github/workflows) |
| Ops scripts | [`ops`](ops) |
| Decisions | [`docs/adr`](docs/adr) |
| Cost and teardown | [`docs/cost.md`](docs/cost.md) |
| Report | [`docs/REPORT.md`](docs/REPORT.md) |

## Deploy from zero

Everything runs from AWS CloudShell (or any shell with AWS credentials for a non-root IAM user):

```bash
git clone https://github.com/azamatzautbek/dv-azamat-zautbek-1144-campus-platform.git && cd dv-azamat-zautbek-1144-campus-platform
ops/tf-state-bootstrap.sh                                  # once: S3 bucket for Terraform state
cd infra/terraform && terraform init -backend-config=backend.hcl && terraform apply && cd ../..
ops/secrets-init.sh                                        # generate + store all secrets (policy-checked)
ops/remote.sh 'ops/platform-install.sh' 1800                # ESO, Prometheus/Grafana, Loki/Alloy, alerts
# GitHub: repo variables AWS_ROLE_ARN (terraform output github_actions_role_arn) and APP_URL,
# environments "staging" and "prod" (prod: required reviewer). Then:
#   Actions -> cd -> Run workflow   (builds :<sha>, pushes to ECR, runs ops/deploy.sh <sha>)
ops/healthcheck.sh "$(cd infra/terraform && terraform output -raw app_url)"
```

## Roll back

- One workflow run: **Actions → rollback → Run workflow** (empty tag = `kubectl rollout undo`, or `v0.2.0`).
- Or from CloudShell: `ops/remote.sh 'ops/rollback.sh'` / `ops/remote.sh 'ops/rollback.sh v0.2.0'`.

## Links

- App: `terraform output app_url` (Elastic IP, Traefik) · Grafana: `terraform output grafana_url`
  (dashboard **Canteen menu — dv-azamat-zautbek-1144**)
- Report: [`docs/REPORT.md`](docs/REPORT.md) (AWS account activation failed; see the status note)

## Operations scripts (`ops/`)

| Script | What it does |
|---|---|
| `ops/backup.sh [-n ns] [-b bucket]` | `pg_dump -Fc` of `campus` from `postgres-0` → `s3://dv-azamat-zautbek-1144-backups/postgres/` |
| `ops/restore.sh [-y] [latest\|<key>]` | downloads a dump and runs `pg_restore --clean`, re-applies grants, prints the item count |
| `ops/healthcheck.sh <url> [timeout]` | checks `/healthz`, `/readyz` and `db_up 1.0` in `/metrics`; exit 1 if anything fails |
| `ops/check-password.sh` | checks a password from stdin against the variant policy (15 chars, symbol) |

All scripts use `set -euo pipefail`, print usage on bad arguments (exit 2) and exit non-zero on failure.
Scheduled backups run as the Kubernetes CronJob `postgres-backup` at `11 2 * * *` UTC.

## Troubleshooting: the app is down

Run these on the k3s server (`aws ssm start-session --target <server-instance-id>`):

```bash
ops/healthcheck.sh http://<ingress-ip>                       # which check fails?
kubectl -n dv-azamat-zautbek-1144 get pods -o wide             # CrashLoopBackOff? Pending? which node?
kubectl -n dv-azamat-zautbek-1144 describe pod <pod>           # events: probes, image pull, OOMKilled
kubectl -n dv-azamat-zautbek-1144 logs deploy/canteen --tail=50  # JSON logs, CONFIG ERROR lines
kubectl -n dv-azamat-zautbek-1144 get events --sort-by=.lastTimestamp | tail
kubectl get nodes; kubectl top nodes                           # node NotReady, CPU/memory pressure
sudo journalctl -u k3s --since "15 min ago"                    # k3s server (k3s-agent on the agent node)
sudo ss -tlnp | grep -E ':80|:443|:6443'                       # is Traefik / the API listening?
curl -s localhost:10254/metrics >/dev/null || true             # (Traefik metrics, if enabled)
kubectl -n dv-azamat-zautbek-1144 exec postgres-0 -- pg_isready -U postgres   # database up?
```

---

## Template documentation

### campus-app — final project template

> **CSS4003 DevOps 2 — Final Project template (Narxoz University).** Click **“Use this template”** to create your own public repo.
> Assignment: [final-project.pdf](https://weeebdev-edu.github.io/css4003/pdfs/final-project.pdf) · Rubric: [final-project-rubric.pdf](https://weeebdev-edu.github.io/css4003/pdfs/final-project-rubric.pdf) · Report template: [final-project-report-template.pdf](https://weeebdev-edu.github.io/css4003/pdfs/final-project-report-template.pdf) · Free tier guide: [free-tier-guide.pdf](https://weeebdev-edu.github.io/css4003/pdfs/free-tier-guide.pdf)


A small, production-shaped web service that you **deploy and operate** for your
final project. The app is done for you, already observable and configurable.
Your job is everything around it: infrastructure, containers, orchestration,
CI/CD, secrets, monitoring, logging, security and the database.

Click **Use this template** to create your own repository (public, so it works
as a portfolio). Read your course's final-project assignment for the exact
requirements and your personal variant.

## What the app does

- Stores **items** (title, description) in a relational database:
  **PostgreSQL** or **MySQL**.
- Stores **attachments** in object storage: a local folder, **Amazon S3** or
  **Google Cloud Storage**.
- Optionally records every write as an event in **ClickHouse** (analytics).
- Exposes **health checks**, **Prometheus metrics** and **JSON logs**.
- Has a **password policy checker** you can use in your security checks.

## Run it locally (5 minutes)

You need Docker with Compose.

```bash
cp .env.example .env            # edit the values; never commit .env
docker compose up --build       # app + PostgreSQL
curl localhost:8000/readyz      # {"ready":true,...}
curl -X POST localhost:8000/api/items -H 'content-type: application/json' -d '{"title":"hello"}'
```

Other local setups:

```bash
# MySQL instead of PostgreSQL: switch DB_URL in .env to the mysql line, then
docker compose --profile mysql up --build
# ClickHouse analytics: uncomment CLICKHOUSE_URL in .env, then
docker compose --profile clickhouse up --build
# Prometheus (:9090) + Grafana (:3000, admin / GRAFANA_ADMIN_PASSWORD) with a ready dashboard
docker compose --profile monitoring up --build
# Port already taken on your machine? APP_PORT=8080 GRAFANA_PORT=3300 docker compose ...
```

Run the tests and the linter without Docker:

```bash
make venv && make test && make lint
```

## Configuration (environment variables)

Every setting is an environment variable. **Any secret can instead be read from
a file**: set `NAME_FILE=/path/to/file` (this is how Kubernetes and Docker
secrets are mounted).

| Variable | Required | Example / default | Meaning |
|---|---|---|---|
| `SECRET_KEY` | **yes** | 48 random chars | App secret. The app refuses to start if it's missing or shorter than 32 characters. |
| `DB_URL` | **yes** | `postgresql+psycopg://app_rw:${DB_PASSWORD}@db:5432/campus` | Database. Use `mysql+pymysql://...` for MySQL. |
| `DB_PASSWORD` | if `DB_URL` has `${DB_PASSWORD}` | from your secret manager | Filled into `DB_URL` and URL-encoded by the app. |
| `CLICKHOUSE_URL` | no | `clickhouse://analytics:PW@clickhouse:8123/campus` | Enables the ClickHouse events table. |
| `STORAGE_BACKEND` | no | `local` · `s3` · `gcs` | Where attachments go. |
| `BUCKET` | for s3/gcs | `ivanov-230103-files` | Bucket name (or a folder for `local`). |
| `APP_NAME` | no | `campus-app` | Shown on the home page. |
| `APP_OWNER` | no | `Ivanov Ivan (230103001)` | **Put your name and ID here.** Shown on `/` and `/info`. |
| `APP_VERSION`, `GIT_SHA` | no | set by your CI | Shown on `/info`; useful to prove which release is running. |
| `LOG_LEVEL`, `LOG_FORMAT` | no | `INFO`, `json` | Logging. Keep JSON in production. |
| `PASSWORD_MIN_LENGTH` | no | `12` | Used by the password checker. |

Cloud credentials are **not** configured here. boto3 (AWS) and
google-cloud-storage (GCP) use their default credential chains: an instance
role or service account in the cloud, `AWS_ENDPOINT_URL` for local emulators.
Never put access keys in the image, the repo or `.env` files you commit.

## Endpoints

| Method & path | What it does |
|---|---|
| `GET /` | HTML page with app name, owner, version and the host that served it |
| `GET /info` | JSON: version, git sha, hostname, db engine, storage backend |
| `GET /healthz` | Liveness: the process is up (no dependencies checked) |
| `GET /readyz` | Readiness: database and storage reachable, else **503** |
| `GET /metrics` | Prometheus: `http_requests_total`, `http_request_duration_seconds`, `items_total`, `db_up` |
| `GET/POST /api/items` | List (with `limit`, `offset`) / create items |
| `GET/PUT/DELETE /api/items/{id}` | Read / update / delete one item |
| `POST/GET /api/items/{id}/attachment` | Upload / download a file (multipart field `file`, max 10 MB) |
| `POST /api/admin/check-password` | `{"password": "..."}` → which policy rules pass |

Interactive API docs: `http://localhost:8000/docs`.

## What's in the repo

```
app/                 the service (FastAPI, SQLAlchemy, prometheus-client)
app/sql/             EXAMPLE least-privilege roles for PostgreSQL / MySQL, ClickHouse DDL
tests/               pytest suite (uses SQLite, no services needed)
Dockerfile           multi-stage, non-root, with HEALTHCHECK
compose.yaml         LOCAL development only
deploy/local/        Prometheus + Grafana config for the local monitoring profile
.github/workflows/   ci.yml: lint + tests only
```

## What is deliberately left for you

The template stops at "runs on my laptop". Your project adds, depending on your
course and variant:

- **Infrastructure as code** (Terraform) for your cloud: AWS **or** GCP.
- **Networking**: your own VPC, subnets and firewall rules; the database is
  never reachable from the internet.
- **Orchestration**: Kubernetes manifests or a Helm chart (Deployment,
  Service, Ingress, probes using `/healthz` and `/readyz`, resource limits,
  autoscaling), or the platform your variant requires.
- **Database**: your own PostgreSQL / MySQL (and ClickHouse if your variant
  has it) with separate roles (`admin`, `app_rw`, `app_ro`), a password policy
  and backups. Start from `app/sql/`, then harden it.
- **Secrets**: a cloud secret manager (AWS Secrets Manager / SSM Parameter
  Store, or GCP Secret Manager), delivered to the app as env vars or files.
- **CI/CD**: extend `ci.yml` with image build, security checks (secret scan,
  image scan, dependency audit, password policy), push to a registry, deploy
  and rollback.
- **Monitoring and logging**: scrape `/metrics`, dashboards, alert rules,
  central collection of the JSON logs.

Keep the app code mostly as it is: you're graded on how you build, ship, secure
and run it, not on new features.
