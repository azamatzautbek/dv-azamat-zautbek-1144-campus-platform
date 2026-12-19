#!/usr/bin/env bash
# Shared settings for the LOCAL FALLBACK (k3d on Docker Desktop). Works in Git Bash on Windows.
# shellcheck disable=SC2034  # variables are used by the scripts that source this file
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
CLUSTER="${CLUSTER:-$PREFIX}"
K3S_IMAGE="${K3S_IMAGE:-rancher/k3s:v1.33.5-k3s1}"
HTTP_PORT="${HTTP_PORT:-8080}"
APP_URL="${APP_URL:-http://localhost:$HTTP_PORT}"
GRAFANA_HOST="${GRAFANA_HOST:-grafana.127.0.0.1.nip.io}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Git Bash: Windows binaries (helm.exe, kubectl.exe, docker.exe) need C:/... paths, not /c/...
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
ROOT="$(winpath "$ROOT")"
export MSYS_NO_PATHCONV=1 # Git Bash: do not rewrite /paths in arguments

genpw() { # >= 15 chars with upper, lower, digit and a symbol (variant policy)
  local base
  base="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20 || true)"
  printf '%s-Q7x' "$base"
}

s3cli() { # run aws-cli commands against the local S3 inside the cluster
  local user pw
  user="$("$KUBECTL" -n "$NAMESPACE" get secret minio -o jsonpath='{.data.user}' | base64 -d)"
  pw="$("$KUBECTL" -n "$NAMESPACE" get secret minio -o jsonpath='{.data.password}' | base64 -d)"
  "$KUBECTL" -n "$NAMESPACE" run "awscli-$RANDOM" --rm -i --quiet --restart=Never --pod-running-timeout=20m \
    --image=public.ecr.aws/aws-cli/aws-cli:2.27.0 \
    --env="AWS_ACCESS_KEY_ID=$user" --env="AWS_SECRET_ACCESS_KEY=$pw" --env="AWS_DEFAULT_REGION=us-east-1" \
    --env="AWS_ENDPOINT_URL=http://s3:8333" --env="HOME=/tmp" --command -- sh -c "$1"
}
