#!/usr/bin/env bash
set -euo pipefail

PREFIX=ci-andrei-pryakhin-4047
REGION=${AWS_REGION:-us-east-1}
BUCKET=$PREFIX-data
NAMESPACE=$PREFIX
export AWS_DEFAULT_REGION=$REGION

instance_id() {
  aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$PREFIX-$1" "Name=instance-state-name,Values=running,stopped" \
    --query 'Reservations[].Instances[0].InstanceId' --output text | awk '{print $1}'
}

alb_url() {
  echo "https://$(aws elbv2 describe-load-balancers --names "$PREFIX-alb" --query 'LoadBalancers[0].DNSName' --output text)"
}

# Runs a shell command on an instance through SSM Run Command and prints its output.
remote() {
  local id=$1 cmd=$2 timeout=${3:-600} command_id status result
  command_id=$(aws ssm send-command --instance-ids "$id" --document-name AWS-RunShellScript \
    --timeout-seconds "$timeout" --parameters "$(jq -cn --arg c "$cmd" '{commands: [$c]}')" \
    --query Command.CommandId --output text)
  while true; do
    sleep 3
    status=$(aws ssm get-command-invocation --command-id "$command_id" --instance-id "$id" \
      --query Status --output text 2>/dev/null || echo Pending)
    case $status in Pending|InProgress|Delayed) continue ;; esac
    break
  done
  result=$(aws ssm get-command-invocation --command-id "$command_id" --instance-id "$id" --output json)
  jq -r '.StandardOutputContent' <<<"$result"
  jq -r '.StandardErrorContent | select(length > 0)' <<<"$result" >&2
  [ "$status" = Success ]
}

kube() {
  remote "$(instance_id k3s-server)" "export KUBECONFIG=/etc/rancher/k3s/k3s.yaml; kubectl $*"
}
