#!/usr/bin/env bash
# Shared settings for the ops scripts. Every value can be overridden from the environment.
# Variant: dv-azamat-zautbek-1144
PREFIX="${PREFIX:-dv-azamat-zautbek-1144}"
NAMESPACE="${NAMESPACE:-$PREFIX}"
AWS_REGION="${AWS_REGION:-us-east-1}"
BACKUP_BUCKET="${BACKUP_BUCKET:-${PREFIX}-backups}"
DB_POD="${DB_POD:-postgres-0}"
DB_NAME="${DB_NAME:-campus}"
DB_ADMIN="${DB_ADMIN:-admin}"
KUBECTL="${KUBECTL:-kubectl}"

log() { printf '%s [%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(basename "$0")" "$*" >&2; }
die() { log "ERROR: $*"; exit "${2:-1}"; }
need() { for c in "$@"; do command -v "$c" >/dev/null 2>&1 || die "required command not found: $c" 3; done; }
