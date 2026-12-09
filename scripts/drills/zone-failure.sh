#!/usr/bin/env bash
# Takes one availability zone out of the cluster and back.
#   scripts/drills/zone-failure.sh fail us-east-1a
#   scripts/drills/zone-failure.sh restore us-east-1a
set -euo pipefail
cd "$(dirname "$0")"
source ../lib.sh

action=${1:?usage: zone-failure.sh fail|restore <zone>}
zone=${2:-us-east-1a}
asg=$PREFIX-k3s-agents

app_subnets() {
  aws ec2 describe-subnets --filters "Name=tag:Project,Values=$PREFIX" "Name=tag:Tier,Values=app" "$@" \
    --query 'Subnets[].SubnetId' --output text | tr '\t' ','
}

case $action in
  fail)
    ./probe.sh 420 > /tmp/zone-failure-probe.log &
    probe=$!
    survivors=$(aws ec2 describe-subnets --filters "Name=tag:Project,Values=$PREFIX" "Name=tag:Tier,Values=app" \
      --query "Subnets[?AvailabilityZone!='$zone'].SubnetId" --output text | tr '\t' ',')
    echo "== 1. remove the $zone subnet from the node group: $survivors"
    aws autoscaling update-auto-scaling-group --auto-scaling-group-name "$asg" --vpc-zone-identifier "$survivors"

    echo "== 2. cordon and drain every node in $zone"
    kube "cordon -l topology.kubernetes.io/zone=$zone"
    kube "drain -l topology.kubernetes.io/zone=$zone --ignore-daemonsets --delete-emptydir-data --timeout=180s"

    sleep 60
    kube "get nodes -L topology.kubernetes.io/zone"
    kube "-n $NAMESPACE get pods -o wide"
    wait "$probe"
    cat /tmp/zone-failure-probe.log
    ;;
  restore)
    echo "== put both app subnets back and uncordon $zone"
    aws autoscaling update-auto-scaling-group --auto-scaling-group-name "$asg" --vpc-zone-identifier "$(app_subnets)"
    kube "uncordon -l topology.kubernetes.io/zone=$zone"
    kube "get nodes -L topology.kubernetes.io/zone"
    ;;
  *) echo "unknown action $action"; exit 1 ;;
esac
