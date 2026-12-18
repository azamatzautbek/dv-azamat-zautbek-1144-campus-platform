#!/usr/bin/env bash
# Restore the PostgreSQL database from a backup in S3 (latest one by default).
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"

usage() {
  cat >&2 <<EOF
Usage: $(basename "$0") [-n namespace] [-b bucket] [-y] [latest|<s3 key>]
  Downloads a pg_dump file from s3://\$BUCKET and restores it into '$DB_NAME' (pg_restore --clean).
  -n  Kubernetes namespace (default: $NAMESPACE)
  -b  S3 bucket            (default: $BACKUP_BUCKET)
  -y  do not ask for confirmation
  Example: $(basename "$0") -y latest
Exit codes: 0 ok, 1 restore failed, 2 bad usage, 3 missing tool, 4 no backup found
EOF
  exit 2
}

yes=0
while getopts ":n:b:yh" opt; do
  case "$opt" in
    n) NAMESPACE="$OPTARG" ;;
    b) BACKUP_BUCKET="$OPTARG" ;;
    y) yes=1 ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -le 1 ] || usage
what="${1:-latest}"

need "$KUBECTL" aws
if [ "$what" = "latest" ]; then
  key="$(aws s3api list-objects-v2 --region "$AWS_REGION" --bucket "$BACKUP_BUCKET" --prefix postgres/ \
    --query 'sort_by(Contents,&LastModified)[-1].Key' --output text 2>/dev/null || true)"
  [ -n "$key" ] && [ "$key" != "None" ] || die "no backups in s3://$BACKUP_BUCKET/postgres/" 4
else
  key="$what"
fi

if [ "$yes" -ne 1 ]; then
  read -r -p "Restore s3://$BACKUP_BUCKET/$key into $NAMESPACE/$DB_POD ($DB_NAME)? [y/N] " ans
  [ "$ans" = "y" ] || die "aborted" 1
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
log "downloading s3://$BACKUP_BUCKET/$key"
aws s3 cp --only-show-errors --region "$AWS_REGION" "s3://$BACKUP_BUCKET/$key" "$tmp" || die "download failed"

log "restoring into $DB_NAME"
"$KUBECTL" -n "$NAMESPACE" exec -i "$DB_POD" -- \
  sh -c "pg_restore -U postgres --clean --if-exists --no-owner --role=$DB_ADMIN -d '$DB_NAME'" <"$tmp" \
  || die "pg_restore failed"
# grants are not part of a --no-owner restore of the table, re-apply them
"$KUBECTL" -n "$NAMESPACE" exec -i "$DB_POD" -- psql -v ON_ERROR_STOP=1 -U postgres -d "$DB_NAME" \
  -f /docker-entrypoint-initdb.d/grants.sql >/dev/null || die "re-applying grants failed"

count="$("$KUBECTL" -n "$NAMESPACE" exec "$DB_POD" -- psql -U postgres -d "$DB_NAME" -tAc 'SELECT count(*) FROM items')"
log "restore ok: items=$count"
