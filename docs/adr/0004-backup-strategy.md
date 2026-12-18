# ADR 0004 — Backups: pg_dump CronJob to S3 with a 14-day lifecycle

- Status: accepted (2026-12-19)
- Variant: `backup_cron_utc = 11 2 * * *`, `backup_retention_days = 14`

## Decision
- A Kubernetes **CronJob** `postgres-backup` runs at **02:11 UTC** every day (`timeZone: Etc/UTC`,
  `concurrencyPolicy: Forbid`): an init container runs `pg_dump -Fc campus`, a second container uploads
  it with the instance role to `s3://dv-azamat-zautbek-1144-backups/postgres/campus-<UTC timestamp>.dump`.
- The bucket is private, encrypted (SSE-KMS), versioned, and an **S3 lifecycle rule expires objects
  under `postgres/` after 14 days** (Terraform `backup_retention_days`).
- `ops/backup.sh` does an on-demand backup; `ops/restore.sh latest` restores the newest dump with
  `pg_restore --clean` and re-applies the grants. The restore is tested (drop data → restore → data back).

## Alternatives
- **pgBackRest / WAL archiving (PITR)**: better RPO, much more setup.
- **EBS snapshots of the PVC volume**: crash-consistent only, tied to one AZ/volume, harder to restore one DB.

## Consequences
+ Simple, logical backups that restore into any PostgreSQL 18; RPO = 24 h (acceptable for a menu).
+ Retention is enforced by S3, not by a script that could fail.
− A dump of a large DB would be slow; for this data size it takes seconds.
