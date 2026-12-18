#!/usr/bin/env bash
# Run a command on the k3s server through SSM Run Command (no SSH, no open port 22) and print its output.
# Used by operators from AWS CloudShell and by CD. Needs: aws CLI with ssm:SendCommand on the server.
#   ops/remote.sh 'kubectl get nodes'
set -euo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "$0")/lib.sh"
[ $# -ge 1 ] || { echo "Usage: $(basename "$0") '<command>' [timeout-seconds=900]" >&2; exit 2; }
cmd="$1"
timeout="${2:-900}"
need aws python3

instance="${SERVER_INSTANCE_ID:-$(aws ec2 describe-instances --region "$AWS_REGION" \
  --filters "Name=tag:Name,Values=${PREFIX}-k3s-server" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)}"
[ -n "$instance" ] && [ "$instance" != "None" ] || die "k3s server instance not found"

params="$(python3 -c 'import json,sys; print(json.dumps({"commands":["set -euo pipefail","export KUBECONFIG=/etc/rancher/k3s/k3s.yaml","cd /opt/platform",sys.argv[1]],"executionTimeout":[sys.argv[2]]}))' "$cmd" "$timeout")"
id="$(aws ssm send-command --region "$AWS_REGION" --instance-ids "$instance" --document-name AWS-RunShellScript \
  --comment "${PREFIX} ops/remote.sh" --parameters "$params" --query Command.CommandId --output text)"
log "command $id on $instance"

status=Pending
while :; do
  sleep 5
  status="$(aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$id" --instance-id "$instance" \
    --query Status --output text 2>/dev/null || echo Pending)"
  case "$status" in Pending | InProgress | Delayed) continue ;; *) break ;; esac
done
aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$id" --instance-id "$instance" \
  --query StandardOutputContent --output text
err="$(aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$id" --instance-id "$instance" \
  --query StandardErrorContent --output text)"
[ -z "$err" ] || [ "$err" = "None" ] || echo "$err" >&2
[ "$status" = "Success" ] || die "remote command finished with status $status"
