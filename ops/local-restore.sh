#!/usr/bin/env bash
# LOCAL FALLBACK restore: newest pg_dump from the local S3 (or a given key) -> pg_restore --clean -> grants.
set -euo pipefail
# shellcheck source=ops/local-lib.sh
source "$(dirname "$0")/local-lib.sh"
[ $# -le 1 ] || { echo "Usage: $(basename "$0") [latest|postgres/<file>.dump]" >&2; exit 2; }
need "$KUBECTL"
what="${1:-latest}"
if [ "$what" = latest ]; then
  what="postgres/$(s3cli "aws s3 ls s3://${PREFIX}-backups/postgres/" | awk '{print $NF}' | grep '\.dump$' | sort | tail -1)"
fi
[ "$what" != "postgres/" ] || die "no backups found" 4
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
log "downloading $what"
s3cli "aws s3 cp --only-show-errors s3://${PREFIX}-backups/$what -" >"$tmp"
[ -s "$tmp" ] || die "empty download"
log "restoring $(wc -c <"$tmp") bytes into $DB_NAME"
"$KUBECTL" -n "$NAMESPACE" exec -i "$DB_POD" -- sh -c "cat > /tmp/restore.dump"  <"$tmp"
"$KUBECTL" -n "$NAMESPACE" exec "$DB_POD" -- sh -c \
  "pg_restore -U postgres --clean --if-exists --no-owner --role=$DB_ADMIN -d $DB_NAME /tmp/restore.dump && rm /tmp/restore.dump"
"$KUBECTL" -n "$NAMESPACE" exec "$DB_POD" -- psql -q -v ON_ERROR_STOP=1 -U postgres -d "$DB_NAME" \
  -f /docker-entrypoint-initdb.d/grants.sql >/dev/null
log "restore ok: items=$("$KUBECTL" -n "$NAMESPACE" exec "$DB_POD" -- psql -U postgres -d "$DB_NAME" -tAc 'SELECT count(*) FROM items')"
