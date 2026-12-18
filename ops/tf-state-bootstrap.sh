#!/usr/bin/env bash
# One-time: create the S3 bucket for Terraform remote state and write infra/terraform/backend.hcl.
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"

[ $# -eq 0 ] || { echo "Usage: $(basename "$0")" >&2; exit 2; }
need aws
account="$(aws sts get-caller-identity --query Account --output text)" || die "no AWS credentials"
bucket="${PREFIX}-tfstate-${account}"

if ! aws s3api head-bucket --bucket "$bucket" 2>/dev/null; then
  log "creating state bucket $bucket"
  if [ "$AWS_REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$bucket" --region "$AWS_REGION" >/dev/null
  else
    aws s3api create-bucket --bucket "$bucket" --region "$AWS_REGION" \
      --create-bucket-configuration LocationConstraint="$AWS_REGION" >/dev/null
  fi
  aws s3api put-bucket-versioning --bucket "$bucket" --versioning-configuration Status=Enabled
  aws s3api put-public-access-block --bucket "$bucket" --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
  aws s3api put-bucket-encryption --bucket "$bucket" --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"aws:kms"}}]}'
fi

cat >"$(dirname "$0")/../infra/terraform/backend.hcl" <<HCL
bucket       = "$bucket"
key          = "platform/terraform.tfstate"
region       = "$AWS_REGION"
encrypt      = true
use_lockfile = true
HCL
log "backend.hcl written (bucket $bucket)"
