#!/usr/bin/env bash
# Kills one app pod, then terminates one k3s agent VM, while the probe keeps hitting the ALB.
set -euo pipefail
cd "$(dirname "$0")"
source ../lib.sh

./probe.sh 420 > /tmp/self-healing-probe.log &
probe=$!

echo "== 1. delete one app pod"
pod=$(kube "-n $NAMESPACE get pods -l app=rehearsal-rooms -o jsonpath={.items[0].metadata.name}" | head -1)
kube "-n $NAMESPACE delete pod $pod"
sleep 20
kube "-n $NAMESPACE get pods -o wide"

echo "== 2. terminate one agent VM, the Auto Scaling group must replace it"
asg=$PREFIX-k3s-agents
victim=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$asg" \
  --query 'AutoScalingGroups[0].Instances[0].InstanceId' --output text)
victim_ip=$(aws ec2 describe-instances --instance-ids "$victim" --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text)
node="ip-${victim_ip//./-}"
echo "terminating $victim ($node)"
aws autoscaling terminate-instance-in-auto-scaling-group --instance-id "$victim" --no-should-decrement-desired-capacity >/dev/null
sleep 30
kube "delete node $node --wait=false"

echo "waiting for the group to have a new InService instance"
until [ "$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$asg" \
  --query "length(AutoScalingGroups[0].Instances[?LifecycleState=='InService'])" --output text)" -ge 2 ]; do sleep 10; done
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$asg" \
  --query 'AutoScalingGroups[0].Instances[].[InstanceId,AvailabilityZone,LifecycleState]' --output table

echo "waiting for the new node to join"
sleep 120
kube "get nodes -L topology.kubernetes.io/zone"
kube "-n $NAMESPACE get pods -o wide"

wait "$probe"
cat /tmp/self-healing-probe.log
