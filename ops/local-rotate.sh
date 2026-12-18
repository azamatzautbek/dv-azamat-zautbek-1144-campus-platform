#!/usr/bin/env bash
# LOCAL FALLBACK rotation of the app_rw password: new value (policy-checked) -> Kubernetes Secrets
# (in the cloud: Secrets Manager -> ESO) -> ALTER ROLE -> rolling restart -> readiness check.
set -euo pipefail
# shellcheck source=ops/local-lib.sh
source "$(dirname "$0")/local-lib.sh"
[ $# -eq 0 ] || { echo "Usage: $(basename "$0")" >&2; exit 2; }
need "$KUBECTL"
new="$(genpw)"
printf '%s' "$new" | "$(dirname "$0")/check-password.sh" >/dev/null || die "policy"
b64="$(printf '%s' "$new" | base64 | tr -d '\n')"
log "1/4 ALTER ROLE app_rw (passwordcheck enforces min length 15)"
printf "ALTER ROLE app_rw PASSWORD '%s';\n" "$new" \
  | "$KUBECTL" -n "$NAMESPACE" exec -i "$DB_POD" -- psql -q -v ON_ERROR_STOP=1 -U postgres -d "$DB_NAME"
log "2/4 updating Secrets postgres.app_rw and canteen-app.db_password"
"$KUBECTL" -n "$NAMESPACE" patch secret postgres -p "{\"data\":{\"app_rw\":\"$b64\"}}" >/dev/null
"$KUBECTL" -n "$NAMESPACE" patch secret canteen-app -p "{\"data\":{\"db_password\":\"$b64\"}}" >/dev/null
log "3/4 rolling restart"
"$KUBECTL" -n "$NAMESPACE" rollout restart deployment/canteen >/dev/null
"$KUBECTL" -n "$NAMESPACE" rollout status deployment/canteen --timeout=180s
log "4/4 app still works:"
"$(dirname "$0")/healthcheck.sh" "$APP_URL" 10
