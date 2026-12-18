#!/usr/bin/env bash
# LOCAL FALLBACK deploy: build the image tagged with the git SHA (or a semver tag), import it into
# k3d (stands in for ECR), pin it in a generated overlay and roll it out. Never ":latest".
#   ops/local-deploy.sh            -> tag = current git SHA
#   ops/local-deploy.sh v0.2.0     -> builds that git tag
set -euo pipefail
# shellcheck source=ops/local-lib.sh
source "$(dirname "$0")/local-lib.sh"
[ $# -le 1 ] || { echo "Usage: $(basename "$0") [git-tag-or-sha]" >&2; exit 2; }
need docker k3d "$KUBECTL" git
ref="${1:-HEAD}"
sha="$(git -C "$ROOT" rev-parse "$ref^{commit}")" || die "unknown git ref $ref" 2
tag="${1:-$sha}"
[ "$tag" != "latest" ] || die "refusing :latest" 2
image="canteen-menu:$tag"

if ! docker image inspect "$image" >/dev/null 2>&1; then
  log "building $image from $sha"
  src="$(mktemp -d)"
  git -C "$ROOT" archive "$sha" | tar -x -C "$src"
  docker build -q -t "$image" "$(winpath "$src")" >/dev/null
  rm -rf "$src"
fi
log "image $image: $(docker image inspect "$image" --format '{{.Size}}' | awk '{printf "%.0f MB", $1/1024/1024}') user=$(docker image inspect "$image" --format '{{.Config.User}}')"
k3d image import "$image" -c "$CLUSTER" >/dev/null

live="$ROOT/k8s/overlays/local-live"
mkdir -p "$live"
cat >"$live/kustomization.yaml" <<YAML
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../local
images:
  - name: canteen-menu
    newName: canteen-menu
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
"$KUBECTL" apply -k "$live" >/dev/null
"$KUBECTL" -n "$NAMESPACE" annotate deployment/canteen --overwrite \
  kubernetes.io/change-cause="deploy $tag ($(date -u +%FT%TZ))" >/dev/null
"$KUBECTL" -n "$NAMESPACE" rollout status deployment/canteen --timeout=300s
log "deployed $image -> $APP_URL"
