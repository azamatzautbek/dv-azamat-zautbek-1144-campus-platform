#!/usr/bin/env bash
# Generate every secret value (policy-checked) and store it in AWS Secrets Manager.
# Values never touch git, Terraform state or CI logs. Existing values are kept unless -f.
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"

force=0
while getopts ":fh" opt; do
  case "$opt" in
    f) force=1 ;;
    *) echo "Usage: $(basename "$0") [-f]   (-f overwrites existing values)" >&2; exit 2 ;;
  esac
done
need aws python3

gen() { # 24 chars: upper, lower, digits and URL-safe symbols (-._~) -> passes min 15 + symbol
  python3 -c 'import secrets,string
a=string.ascii_letters+string.digits
while True:
    p="".join(secrets.choice(a) for _ in range(20))+secrets.choice("-._~")+secrets.choice("-._~")+secrets.choice(string.digits)+secrets.choice(string.ascii_uppercase)
    p="".join(secrets.SystemRandom().sample(p,len(p)))
    if any(c.islower() for c in p) and any(c.isupper() for c in p): print(p); break'
}

for name in db/superuser db/admin db/app_rw db/app_ro app/secret_key clickhouse/analytics grafana/admin; do
  id="$PREFIX/$name"
  if [ "$force" -eq 0 ] && aws secretsmanager get-secret-value --region "$AWS_REGION" --secret-id "$id" >/dev/null 2>&1; then
    log "keep  $id (already has a value)"
    continue
  fi
  if [ "$name" = "app/secret_key" ]; then
    value="$(python3 -c 'import secrets; print(secrets.token_urlsafe(48))')"
  else
    value="$(gen)"
    printf '%s' "$value" | "$(dirname "$0")/check-password.sh" >/dev/null || die "generated password failed the policy"
  fi
  aws secretsmanager put-secret-value --region "$AWS_REGION" --secret-id "$id" --secret-string "$value" >/dev/null
  log "set   $id"
done
