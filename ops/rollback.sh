#!/usr/bin/env bash
# Roll back the app: to the previous ReplicaSet (default) or by redeploying an older image tag.
#   ops/rollback.sh            -> kubectl rollout undo
#   ops/rollback.sh v0.2.0     -> ops/deploy.sh v0.2.0
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"

[ $# -le 1 ] || { echo "Usage: $(basename "$0") [image-tag]" >&2; exit 2; }
case "${1:-}" in -h | --help) echo "Usage: $(basename "$0") [image-tag]" >&2; exit 2 ;; esac
need "$KUBECTL"

if [ $# -eq 1 ]; then
  exec "$(dirname "$0")/deploy.sh" "$1"
fi
"$KUBECTL" -n "$NAMESPACE" rollout history deployment/canteen | tail -5
"$KUBECTL" -n "$NAMESPACE" rollout undo deployment/canteen
"$KUBECTL" -n "$NAMESPACE" rollout status deployment/canteen --timeout=180s || die "rollback did not finish"
log "rolled back to: $("$KUBECTL" -n "$NAMESPACE" get deploy canteen -o jsonpath='{.spec.template.spec.containers[0].image}')"
