#!/usr/bin/env bash
# Health check of the Canteen menu service: liveness, readiness and the db_up metric.
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $(basename "$0") <base-url> [timeout-seconds]
  Example: $(basename "$0") http://203.0.113.10 5
Exit codes: 0 healthy, 1 unhealthy, 2 bad usage, 3 missing tool
EOF
  exit 2
}

[ $# -ge 1 ] && [ $# -le 2 ] || usage
case "$1" in -h | --help) usage ;; esac
url="${1%/}"
timeout="${2:-5}"
command -v curl >/dev/null || { echo "curl not found" >&2; exit 3; }

fail=0
check() {
  local name="$1" path="$2" expect="$3" body code
  body="$(mktemp)"
  code="$(curl -s -o "$body" -w '%{http_code}' --max-time "$timeout" "$url$path" || echo 000)"
  if [ "$code" = "200" ] && grep -q "$expect" "$body"; then
    echo "OK   $name ($path -> $code)"
  else
    echo "FAIL $name ($path -> $code) $(head -c 200 "$body")"
    fail=1
  fi
  rm -f "$body"
}

check liveness /healthz '"ok"'
check readiness /readyz '"ready":true'
check database /metrics '^db_up 1.0'
exit "$fail"
