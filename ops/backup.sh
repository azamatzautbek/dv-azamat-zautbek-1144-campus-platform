#!/usr/bin/env bash
# Back up the PostgreSQL database to S3 (custom format, pg_dump -Fc).
# Runs on the k3s server node (or anywhere with kubectl + aws and the instance role).
# The in-cluster CronJob (k8s/base/backup-cronjob.yaml) does the same on the variant schedule 11 2 * * * UTC.
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"

usage() {
  cat >&2 <<EOF
Usage: $(basename "$0") [-n namespace] [-b bucket]
  Dumps database '$DB_NAME' from pod $DB_POD and uploads it to s3://\$BUCKET/postgres/.
  -n  Kubernetes namespace (default: $NAMESPACE)
  -b  S3 bucket            (default: $BACKUP_BUCKET)
Exit codes: 0 ok, 1 backup failed, 2 bad usage, 3 missing tool
EOF
  exit 2
}

while getopts ":n:b:h" opt; do
  case "$opt" in
    n) NAMESPACE="$OPTARG" ;;
    b) BACKUP_BUCKET="$OPTARG" ;;
    *) usage ;;
  esac
done

need "$KUBECTL" aws
key="postgres/${DB_NAME}-$(date -u +%Y%m%dT%H%M%SZ).dump"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

log "dumping $DB_NAME from $NAMESPACE/$DB_POD"
"$KUBECTL" -n "$NAMESPACE" exec "$DB_POD" -- sh -c "pg_dump -U postgres -Fc '$DB_NAME'" >"$tmp" \
  || die "pg_dump failed"
[ -s "$tmp" ] || die "dump is empty"

log "uploading $(du -h "$tmp" | cut -f1) to s3://$BACKUP_BUCKET/$key"
aws s3 cp --only-show-errors --region "$AWS_REGION" "$tmp" "s3://$BACKUP_BUCKET/$key" || die "upload failed"
log "backup ok: s3://$BACKUP_BUCKET/$key"
echo "s3://$BACKUP_BUCKET/$key"
