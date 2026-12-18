# ADR 0002 — Central logging with Grafana Loki + Grafana Alloy

- Status: accepted (2026-12-19)
- Variant: `logging_stack = loki-alloy`

## Context
The app writes one JSON line per request with a `request_id`. We need all pod logs in one place,
a query that follows one request, and a retention policy, on small nodes.

## Decision
- **Loki** in single-binary mode on the server node, filesystem storage on a 5Gi PVC, **retention 7 days**
  (`retention_period: 168h`, compactor deletes old chunks).
- **Alloy** (one instance) discovers pods through the Kubernetes API, adds `namespace/pod/container/app/node`
  labels, parses the app's JSON (`level` as a label, `request_id` as structured metadata — not a label,
  to keep cardinality low) and pushes to Loki.
- Logs are queried in the same Grafana as metrics:
  `{namespace="dv-azamat-zautbek-1144", app="canteen"} | json | request_id="<id>"`.

## Alternatives
- **Fluent Bit → CloudWatch Logs**: not our variant; costs per GB ingested and per query.
- **ELK/OpenSearch**: too heavy for t3.medium nodes.

## Consequences
+ One UI (Grafana) for metrics and logs; dashboards can link both.
+ 7 days covers "what happened last week" and keeps disk usage bounded (< 1 GB at our volume).
− Logs live on one node's disk: losing the server node loses logs (acceptable for a course project;
  production would use S3 as Loki object storage).
