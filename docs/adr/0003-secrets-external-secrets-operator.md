# ADR 0003 — Secrets: AWS Secrets Manager → External Secrets Operator → Kubernetes Secrets

- Status: accepted (2026-12-19)

## Context
DB passwords (superuser, admin, app_rw, app_ro), `SECRET_KEY`, the ClickHouse and Grafana passwords must
never be in git, images, Terraform state or CI logs, and rotation must reach the app.

## Decision
- Terraform creates **only the secret placeholders** in Secrets Manager (`dv-azamat-zautbek-1144/...`).
- `ops/secrets-init.sh` generates the values (checked against the variant policy: ≥15 chars, symbol)
  and writes them with the AWS CLI — values never pass through Terraform.
- **External Secrets Operator** with a `ClusterSecretStore` uses the **node instance role** (IMDSv2,
  hop limit 2) to read them every minute and creates Kubernetes `Secret`s.
- The app reads `SECRET_KEY_FILE` / `DB_PASSWORD_FILE` from a mounted secret volume; Postgres and
  ClickHouse read env vars from the same Secrets.
- Rotation (`ops/rotate-db-password.sh`): new value → Secrets Manager → `ALTER ROLE` → ESO force-sync →
  rolling restart → readiness check.

## Alternatives
- **Sealed Secrets / SOPS in git**: encrypted secrets in git; rotation needs a commit; not a cloud secret manager.
- **CSI Secrets Store driver**: mounts files directly, but more moving parts on k3s; ESO is simpler.
- **A sync script in CI**: CI would need read access to every secret and could leak them into logs.

## Consequences
+ No secret in git, images, state or CI. CI has no permission to read secrets at all.
+ Rotation is one script and is visible in Secrets Manager version history.
− Any pod on a node could use the node role (no IRSA on k3s); mitigated by a narrow role policy
  (only this project's secrets and buckets).
