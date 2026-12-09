#!/bin/bash
# Deletes k3s nodes whose EC2 instance is gone (scale-in, self-healing). Runs every minute on the server.
set -euo pipefail
export PATH="$PATH:/snap/bin" KUBECONFIG=/etc/rancher/k3s/k3s.yaml
source /etc/platform.env
export AWS_DEFAULT_REGION="$REGION"

kubectl get nodes --no-headers | awk '$2 ~ /NotReady/ {print $1}' | while read -r node; do
  ip=$(kubectl get node "$node" -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}')
  running=$(aws ec2 describe-instances --filters "Name=private-ip-address,Values=$ip" \
    "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'length(Reservations[].Instances[])' --output text)
  if [ "$running" = 0 ]; then
    echo "instance $ip is gone, deleting node $node"
    kubectl delete node "$node" --wait=false
  fi
done
