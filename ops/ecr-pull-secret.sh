#!/usr/bin/env bash
# Refresh the image pull secret for ECR (tokens expire after 12h).
# Runs on the k3s server from the systemd timer ecr-pull-secret.timer (every 6h), using the instance role.
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"

[ $# -eq 0 ] || { echo "Usage: $(basename "$0")   (env: NAMESPACE, AWS_REGION, ECR_REGISTRY)" >&2; exit 2; }
need "$KUBECTL" aws
[ -n "${ECR_REGISTRY:-}" ] || die "ECR_REGISTRY is not set" 2

"$KUBECTL" get namespace "$NAMESPACE" >/dev/null 2>&1 || "$KUBECTL" create namespace "$NAMESPACE"
token="$(aws ecr get-login-password --region "$AWS_REGION")" || die "cannot get ECR token (instance role?)"
"$KUBECTL" -n "$NAMESPACE" create secret docker-registry ecr-pull \
  --docker-server="$ECR_REGISTRY" --docker-username=AWS --docker-password="$token" \
  --dry-run=client -o yaml | "$KUBECTL" apply -f - >/dev/null
log "ecr-pull secret refreshed in $NAMESPACE"
