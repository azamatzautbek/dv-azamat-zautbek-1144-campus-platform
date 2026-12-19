#!/usr/bin/env bash
# LOCAL FALLBACK: create the two buckets in the local S3 (SeaweedFS) and try the 14-day lifecycle
# rule on backups (same as aws_s3_bucket_lifecycle_configuration.backups in Terraform).
set -euo pipefail
# shellcheck source=ops/local-lib.sh
source "$(dirname "$0")/local-lib.sh"
[ $# -eq 0 ] || { echo "Usage: $(basename "$0")" >&2; exit 2; }
need "$KUBECTL"
"$KUBECTL" -n "$NAMESPACE" rollout status statefulset/s3 --timeout=600s >/dev/null
s3cli "aws s3 mb s3://${PREFIX}-backups 2>/dev/null; aws s3 mb s3://${PREFIX}-files 2>/dev/null;
  aws s3api put-bucket-lifecycle-configuration --bucket ${PREFIX}-backups --lifecycle-configuration \
  '{\"Rules\":[{\"ID\":\"expire-backups-${BACKUP_RETENTION_DAYS:-14}d\",\"Status\":\"Enabled\",\"Filter\":{\"Prefix\":\"postgres/\"},\"Expiration\":{\"Days\":${BACKUP_RETENTION_DAYS:-14}}}]}' \
  || echo 'lifecycle API not supported by this S3 stand-in (enforced in AWS by Terraform)';
  aws s3 ls; aws s3 ls s3://${PREFIX}-backups/postgres/ || true"
