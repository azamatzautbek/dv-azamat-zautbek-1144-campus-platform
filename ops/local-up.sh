#!/usr/bin/env bash
# LOCAL FALLBACK: the whole platform on k3d (Docker Desktop), 3 nodes, from zero. Idempotent.
#   server-0 (node-role=public: ingress, monitoring), agent-0 (node-role=private: databases),
#   agent-1 (node-role=worker: app replicas) - so a node failure drill keeps the database up.
set -euo pipefail
# shellcheck source=ops/local-lib.sh
source "$(dirname "$0")/local-lib.sh"
[ $# -eq 0 ] || { echo "Usage: $(basename "$0")" >&2; exit 2; }
need docker k3d "$KUBECTL" helm git

if ! k3d cluster list "$CLUSTER" >/dev/null 2>&1; then
  log "1/6 creating k3d cluster $CLUSTER (1 server + 2 agents)"
  k3d cluster create "$CLUSTER" --servers 1 --agents 2 --image "$K3S_IMAGE" \
    -p "$HTTP_PORT:80@loadbalancer" \
    --k3s-node-label "node-role=public@server:0" \
    --k3s-node-label "node-role=private@agent:0" \
    --k3s-node-label "node-role=worker@agent:1" \
    --wait --timeout 300s
fi
"$KUBECTL" config use-context "k3d-$CLUSTER" >/dev/null
# Docker Desktop on Windows: host.docker.internal can resolve to a stale LAN IP -> use 127.0.0.1
api_port="$(docker port "k3d-$CLUSTER-serverlb" 6443/tcp | head -1 | sed 's/.*://')"
"$KUBECTL" config set-cluster "k3d-$CLUSTER" --server="https://127.0.0.1:$api_port" >/dev/null
"$KUBECTL" get nodes -L node-role

log "2/6 secrets"
"$(dirname "$0")/local-secrets.sh"

log "3/6 helm repos"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update >/dev/null

log "4/6 kube-prometheus-stack (Grafana: http://$GRAFANA_HOST:$HTTP_PORT)"
helm upgrade --install kps prometheus-community/kube-prometheus-stack -n monitoring \
  -f "$ROOT/monitoring/kube-prometheus-stack-values.yaml" \
  --set "grafana.ingress.hosts[0]=$GRAFANA_HOST" \
  --wait --timeout 20m

log "5/6 Loki + Alloy"
helm upgrade --install loki grafana/loki -n monitoring -f "$ROOT/logging/loki-values.yaml" --wait --timeout 10m
helm upgrade --install alloy grafana/alloy -n monitoring -f "$ROOT/logging/alloy-values.yaml" --wait --timeout 5m
"$KUBECTL" apply -k "$ROOT/monitoring" >/dev/null

log "6/6 databases, object storage, then the app"
"$KUBECTL" apply -k "$ROOT/k8s/overlays/local" >/dev/null
"$KUBECTL" -n "$NAMESPACE" rollout status statefulset/postgres --timeout=600s
"$KUBECTL" -n "$NAMESPACE" rollout status statefulset/clickhouse --timeout=600s
"$(dirname "$0")/local-buckets.sh"
"$(dirname "$0")/local-deploy.sh"
helm list -A
"$KUBECTL" -n "$NAMESPACE" get pods -o wide
"$(dirname "$0")/healthcheck.sh" "$APP_URL" 10 || true
log "done: app $APP_URL   grafana http://$GRAFANA_HOST:$HTTP_PORT"
