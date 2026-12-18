#!/usr/bin/env bash
# Prove least privilege: app_ro cannot INSERT, app_rw cannot DROP TABLE / CREATE TABLE, admin can do DDL.
# Prints PASS/FAIL per check, exit 1 if any check fails.
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"
[ $# -eq 0 ] || { echo "Usage: $(basename "$0")" >&2; exit 2; }
need "$KUBECTL"

pw() { "$KUBECTL" -n "$NAMESPACE" get secret postgres -o "jsonpath={.data.$1}" | base64 -d; }
as() { # as <role> <sql>  -> runs psql over TCP as that role
  local role="$1" sql="$2" secret_key="$1"
  "$KUBECTL" -n "$NAMESPACE" exec "$DB_POD" -- env PGPASSWORD="$(pw "$secret_key")" \
    psql -h 127.0.0.1 -U "$role" -d "$DB_NAME" -v ON_ERROR_STOP=1 -tAc "$sql" 2>&1
}
fail=0
expect() { # expect <ok|denied> <role> <sql>
  local want="$1" role="$2" sql="$3" out rc=0
  out="$(as "$role" "$sql")" || rc=$?
  if { [ "$want" = ok ] && [ $rc -eq 0 ]; } || { [ "$want" = denied ] && [ $rc -ne 0 ] && grep -q "permission denied\|must be owner" <<<"$out"; }; then
    echo "PASS $role: $sql -> $want"
  else
    echo "FAIL $role: $sql -> expected $want, got rc=$rc: $out"
    fail=1
  fi
}

expect ok     app_ro "SELECT count(*) FROM items"
expect denied app_ro "INSERT INTO items(title) VALUES ('should fail')"
expect ok     app_rw "INSERT INTO items(title, category, price) VALUES ('privilege-test', 'drink', 1) RETURNING id"
expect ok     app_rw "DELETE FROM items WHERE title = 'privilege-test'"
expect denied app_rw "DROP TABLE items"
expect denied app_rw "CREATE TABLE hack(id int)"
expect ok     admin  "CREATE TABLE ddl_test(id int); DROP TABLE ddl_test"
"$KUBECTL" -n "$NAMESPACE" exec "$DB_POD" -- psql -U postgres -d "$DB_NAME" -c '\dp items'
exit "$fail"
