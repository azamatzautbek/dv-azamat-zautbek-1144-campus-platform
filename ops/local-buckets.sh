#!/usr/bin/env bash
# LOCAL FALLBACK: create the two buckets in MinIO and the 14-day lifecycle rule on backups
# (same as aws_s3_bucket_lifecycle_configuration.backups in Terraform).
set -euo pipefail
# shellcheck source=ops/local-lib.sh
source "$(dirname "$0")/local-lib.sh"
[ $# -eq 0 ] || { echo "Usage: $(basename "$0")" >&2; exit 2; }
need "$KUBECTL"
"$KUBECTL" -n "$NAMESPACE" rollout status statefulset/minio --timeout=180s >/dev/null
user="$("$KUBECTL" -n "$NAMESPACE" get secret minio -o jsonpath='{.data.user}' | base64 -d)"
pw="$("$KUBECTL" -n "$NAMESPACE" get secret minio -o jsonpath='{.data.password}' | base64 -d)"
"$KUBECTL" -n "$NAMESPACE" delete pod mc --ignore-not-found >/dev/null
"$KUBECTL" -n "$NAMESPACE" run mc --rm -i --restart=Never --image=quay.io/minio/mc:RELEASE.2025-04-16T18-13-26Z \
  --env="MC_HOST_local=http://$user:$pw@minio:9000" --command -- sh -c "
    mc mb --ignore-existing local/${PREFIX}-backups local/${PREFIX}-files &&
    mc ilm rule add --expire-days ${BACKUP_RETENTION_DAYS:-14} --prefix postgres/ local/${PREFIX}-backups 2>/dev/null || true;
    mc ilm rule ls local/${PREFIX}-backups; mc ls local/${PREFIX}-backups/postgres/ 2>/dev/null || true"
