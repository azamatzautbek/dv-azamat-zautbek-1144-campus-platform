#!/usr/bin/env bash
# Install the cluster platform on the k3s server (idempotent, safe to re-run):
#   External Secrets Operator -> secret store -> kube-prometheus-stack (Prometheus, Alertmanager,
#   Grafana, node-exporter, kube-state-metrics) -> Loki + Alloy -> dashboards/alerts -> app manifests.
# The app image itself is deployed by ops/deploy.sh <tag>.
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"
if [ -f /etc/platform.env ]; then
  set -a
  # shellcheck source=/dev/null
  source /etc/platform.env
  set +a
fi
[ $# -eq 0 ] || { echo "Usage: $(basename "$0")   (run on the k3s server as root)" >&2; exit 2; }
need "$KUBECTL" helm curl
root="$(cd "$(dirname "$0")/.." && pwd)"
# chart versions: pin with e.g. KPS_CHART_VERSION=79.1.0; the versions used are recorded by "helm list" at the end

log "waiting for 2 Ready nodes"
for _ in $(seq 60); do
  [ "$("$KUBECTL" get nodes --no-headers 2>/dev/null | grep -c ' Ready')" -ge 2 ] && break
  sleep 10
done
"$KUBECTL" get nodes -o wide

helm repo add external-secrets https://charts.external-secrets.io >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo update >/dev/null

log "1/5 External Secrets Operator"
helm upgrade --install external-secrets external-secrets/external-secrets -n external-secrets \
  --create-namespace ${ESO_CHART_VERSION:+--version "$ESO_CHART_VERSION"} --set installCRDs=true --wait --timeout 10m
"$KUBECTL" apply -f "$root/k8s/cluster/secretstore.yaml"

log "2/5 namespaces + secrets for monitoring"
"$KUBECTL" create namespace monitoring --dry-run=client -o yaml | "$KUBECTL" apply -f -
"$KUBECTL" apply -f "$root/monitoring/external-secrets.yaml"
"$KUBECTL" -n monitoring wait externalsecret/grafana-admin externalsecret/grafana-datasources \
  --for=condition=Ready --timeout=120s

ip="$(curl -s -H "X-aws-ec2-metadata-token: $(curl -s -X PUT http://169.254.169.254/latest/api/token \
  -H 'X-aws-ec2-metadata-token-ttl-seconds: 60')" http://169.254.169.254/latest/meta-data/public-ipv4)"
log "3/5 kube-prometheus-stack (Grafana at http://grafana.$ip.nip.io)"
helm upgrade --install kps prometheus-community/kube-prometheus-stack -n monitoring ${KPS_CHART_VERSION:+--version "$KPS_CHART_VERSION"} \
  -f "$root/monitoring/kube-prometheus-stack-values.yaml" \
  --set "grafana.ingress.hosts[0]=grafana.$ip.nip.io" --wait --timeout 15m

log "4/5 Loki + Alloy (logging_stack=loki-alloy)"
helm upgrade --install loki grafana/loki -n monitoring ${LOKI_CHART_VERSION:+--version "$LOKI_CHART_VERSION"} \
  -f "$root/logging/loki-values.yaml" --wait --timeout 10m
helm upgrade --install alloy grafana/alloy -n monitoring ${ALLOY_CHART_VERSION:+--version "$ALLOY_CHART_VERSION"} \
  -f "$root/logging/alloy-values.yaml" --wait --timeout 5m

log "5/5 dashboards, alert rules, ServiceMonitors"
"$KUBECTL" apply -k "$root/monitoring"
"$KUBECTL" -n "$NAMESPACE" get pods 2>/dev/null || true
helm list -A
log "platform ready - now deploy the app: ops/deploy.sh <tag>"
