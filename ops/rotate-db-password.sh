#!/usr/bin/env bash
# Rotate the app_rw database password end to end:
#   new value (policy-checked) -> Secrets Manager -> ALTER ROLE -> ESO syncs the K8s Secret -> app restart -> check.
# Runs on the k3s server (instance role may PutSecretValue on its own secrets only).
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"

role="${1:-app_rw}"
case "$role" in app_rw | app_ro) ;; *) echo "Usage: $(basename "$0") [app_rw|app_ro]" >&2; exit 2 ;; esac
need aws "$KUBECTL" python3
id="$PREFIX/db/$role"

new="$(python3 -c 'import secrets,string
a=string.ascii_letters+string.digits
p="".join(secrets.choice(a) for _ in range(20))+"-"+secrets.choice("._~")+secrets.choice(string.digits)+"Q"
print("".join(secrets.SystemRandom().sample(p,len(p))))')"
printf '%s' "$new" | "$(dirname "$0")/check-password.sh" >/dev/null || die "new password failed the policy"
old_ver="$(aws secretsmanager describe-secret --region "$AWS_REGION" --secret-id "$id" --query 'VersionIdsToStages' --output json | python3 -c 'import json,sys; print([k for k,v in json.load(sys.stdin).items() if "AWSCURRENT" in v][0])')"

log "1/5 writing new value to Secrets Manager ($id)"
aws secretsmanager put-secret-value --region "$AWS_REGION" --secret-id "$id" --secret-string "$new" >/dev/null

log "2/5 ALTER ROLE $role in PostgreSQL (passwordcheck enforces min length 15)"
printf "ALTER ROLE %s PASSWORD '%s';\n" "$role" "$new" \
  | "$KUBECTL" -n "$NAMESPACE" exec -i "$DB_POD" -- psql -q -v ON_ERROR_STOP=1 -U postgres -d "$DB_NAME" >/dev/null \
  || { aws secretsmanager update-secret-version-stage --region "$AWS_REGION" --secret-id "$id" \
         --version-stage AWSCURRENT --move-to-version-id "$old_ver" >/dev/null; die "ALTER ROLE failed, secret reverted"; }

log "3/5 forcing External Secrets to sync now"
for es in canteen-app postgres; do
  "$KUBECTL" -n "$NAMESPACE" annotate externalsecret "$es" --overwrite force-sync="$(date +%s)" >/dev/null
done
sleep 10

if [ "$role" = "app_rw" ]; then
  log "4/5 rolling restart of the app (reads DB_PASSWORD_FILE at start)"
  "$KUBECTL" -n "$NAMESPACE" rollout restart deployment/canteen >/dev/null
  "$KUBECTL" -n "$NAMESPACE" rollout status deployment/canteen --timeout=180s
else
  "$KUBECTL" -n "$NAMESPACE" rollout restart deployment/postgres-exporter >/dev/null
fi

log "5/5 checking the app still works"
"$KUBECTL" -n "$NAMESPACE" exec deploy/canteen -- python -c \
  "import urllib.request,json; print(json.load(urllib.request.urlopen('http://127.0.0.1:8000/readyz')))"
log "rotation of $role done (secret version changed from ${old_ver:0:8})"
