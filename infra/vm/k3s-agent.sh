#!/bin/bash
set -euo pipefail
source /opt/platform/common.sh
base_setup

log "waiting for the k3s server at $K3S_SERVER_IP:6443"
until timeout 3 bash -c "</dev/tcp/$K3S_SERVER_IP/6443" 2>/dev/null; do sleep 10; done

export K3S_URL="https://$K3S_SERVER_IP:6443"
install_k3s agent

install_cloudwatch_agent
log "k3s agent joined the cluster"
