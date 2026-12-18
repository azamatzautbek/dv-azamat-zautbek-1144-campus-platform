#!/usr/bin/env bash
# Deploy one immutable image (git SHA or semver tag) to the cluster. Runs on the k3s server
# (CI calls it through SSM Run Command; an operator can run it by hand).
#   ops/deploy.sh <image-tag> [git-ref]
# It checks out the manifests of <git-ref>, pins the image in a generated overlay, applies it and
# waits for the rolling update. "latest" is refused.
set -euo pipefail
# git checkout below rewrites this file: run from a private copy
if [ -z "${DEPLOY_REPO_DIR:-}" ]; then
  DEPLOY_REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
  export DEPLOY_REPO_DIR
  copy="$(mktemp)"
  cp "$0" "$copy"
  exec bash "$copy" "$@"
fi
repo_dir="$DEPLOY_REPO_DIR"
# shellcheck source=ops/lib.sh
source "$repo_dir/ops/lib.sh"
if [ -f /etc/platform.env ]; then
  set -a
  # shellcheck source=/dev/null
  source /etc/platform.env
  set +a
fi

usage() { echo "Usage: $(basename "$0") <image-tag> [git-ref]   e.g. 3f2c1ab... or v1.0.0" >&2; exit 2; }
[ $# -ge 1 ] && [ $# -le 2 ] || usage
tag="$1"
ref="${2:-$1}"
[ "$tag" != "latest" ] || die "refusing to deploy :latest" 2
[ -n "${ECR_REGISTRY:-}" ] || die "ECR_REGISTRY not set (/etc/platform.env)" 2
need "$KUBECTL" git

image="$ECR_REGISTRY/${PREFIX}-canteen-menu"

log "fetching manifests at $ref"
git -C "$repo_dir" fetch --quiet --tags origin
git -C "$repo_dir" checkout --quiet --force "$ref" 2>/dev/null || git -C "$repo_dir" checkout --quiet --force "origin/main"
sha="$(git -C "$repo_dir" rev-parse HEAD)"

"$repo_dir/ops/ecr-pull-secret.sh"

overlay="$repo_dir/k8s/overlays/live"
mkdir -p "$overlay"
cat >"$overlay/kustomization.yaml" <<YAML
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../../base
images:
  - name: canteen-menu
    newName: $image
    newTag: "$tag"
patches:
  - target: { kind: Deployment, name: canteen }
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/env/0/value
        value: "$tag"
      - op: replace
        path: /spec/template/spec/containers/0/env/1/value
        value: "$sha"
YAML

log "applying $image:$tag (manifests $sha)"
"$KUBECTL" apply -k "$overlay"
"$KUBECTL" -n "$NAMESPACE" annotate deployment/canteen --overwrite \
  kubernetes.io/change-cause="deploy $tag (manifests ${sha:0:7}) $(date -u +%FT%TZ)" >/dev/null
"$KUBECTL" -n "$NAMESPACE" rollout status deployment/canteen --timeout=180s \
  || die "rollout did not finish; roll back with: ops/rollback.sh"
log "deployed $tag"
