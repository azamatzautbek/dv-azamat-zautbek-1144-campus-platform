#!/usr/bin/env bash
# Simple load generator (no extra tools): N parallel workers hitting the app for S seconds.
# Prints total requests and non-2xx count - used for the HPA demo and the zero-error rolling update.
#   ops/load.sh http://<ip> 60 20
set -euo pipefail
[ $# -ge 1 ] && [ $# -le 3 ] || { echo "Usage: $(basename "$0") <base-url> [seconds=60] [workers=20]" >&2; exit 2; }
url="${1%/}"; secs="${2:-60}"; workers="${3:-20}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
end=$(( $(date +%s) + secs ))
for w in $(seq "$workers"); do
  (
    while [ "$(date +%s)" -lt "$end" ]; do
      curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 "$url/api/items?limit=50" || echo 000
    done >"$out/$w"
  ) &
done
wait
total="$(cat "$out"/* | wc -l)"
bad="$(cat "$out"/* | grep -vc '^2' || true)"
echo "requests=$total non_2xx=$bad"
[ "$bad" -eq 0 ]
