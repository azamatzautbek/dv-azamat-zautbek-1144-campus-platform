#!/usr/bin/env bash
# LOCAL FALLBACK: generate every secret (policy-checked) and create the Kubernetes Secrets that
# External Secrets Operator would create from AWS Secrets Manager in the cloud setup.
# Existing secrets are kept (idempotent). Values never touch git or the terminal output.
set -euo pipefail
# shellcheck source=ops/local-lib.sh
source "$(dirname "$0")/local-lib.sh"
[ $# -eq 0 ] || { echo "Usage: $(basename "$0")" >&2; exit 2; }
need "$KUBECTL"

for ns in "$NAMESPACE" monitoring; do
  "$KUBECTL" get ns "$ns" >/dev/null 2>&1 || "$KUBECTL" create ns "$ns" >/dev/null
done

exists() { "$KUBECTL" -n "$1" get secret "$2" >/dev/null 2>&1; }
check() { printf '%s' "$1" | "$(dirname "$0")/check-password.sh" >/dev/null || die "generated password failed the policy"; }

if exists "$NAMESPACE" postgres; then
  log "keep postgres/canteen-app/clickhouse/minio secrets"
else
  su="$(genpw)"; adm="$(genpw)"; rw="$(genpw)"; ro="$(genpw)"; ch="$(genpw)"; mpw="$(genpw)"
  for p in "$su" "$adm" "$rw" "$ro" "$ch" "$mpw"; do check "$p"; done
  sk="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 48 || true)"
  "$KUBECTL" -n "$NAMESPACE" create secret generic postgres \
    --from-literal=superuser="$su" --from-literal=admin="$adm" --from-literal=app_rw="$rw" --from-literal=app_ro="$ro" >/dev/null
  "$KUBECTL" -n "$NAMESPACE" create secret generic canteen-app \
    --from-literal=secret_key="$sk" --from-literal=db_password="$rw" --from-literal=clickhouse_password="$ch" >/dev/null
  "$KUBECTL" -n "$NAMESPACE" create secret generic clickhouse --from-literal=password="$ch" >/dev/null
  "$KUBECTL" -n "$NAMESPACE" create secret generic minio --from-literal=user=canteen-minio --from-literal=password="$mpw" >/dev/null
  "$KUBECTL" -n monitoring create secret generic grafana-datasources --from-literal=CLICKHOUSE_PASSWORD="$ch" >/dev/null
  log "created postgres, canteen-app, clickhouse, minio, grafana-datasources"
fi
if ! exists monitoring grafana-admin; then
  gpw="$(genpw)"; check "$gpw"
  "$KUBECTL" -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$gpw" >/dev/null
  log "created grafana-admin (read it with: kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)"
fi
