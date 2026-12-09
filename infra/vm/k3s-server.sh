#!/bin/bash
set -euo pipefail
source /opt/platform/common.sh
base_setup

install -d -m 0700 /var/lib/rancher/k3s/server/manifests
cat > /var/lib/rancher/k3s/server/manifests/traefik-config.yaml <<CONF
apiVersion: helm.cattle.io/v1
kind: HelmChartConfig
metadata:
  name: traefik
  namespace: kube-system
spec:
  valuesContent: |-
    deployment:
      replicas: 2
    service:
      type: NodePort
    ports:
      web:
        nodePort: ${NODEPORT_HTTP}
      websecure:
        nodePort: 30443
CONF

install_k3s server \
  --disable servicelb \
  --node-taint CriticalAddonsOnly=true:NoExecute \
  --secrets-encryption \
  --write-kubeconfig-mode 0600 \
  --tls-san 127.0.0.1

until kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml get nodes >/dev/null 2>&1; do sleep 5; done
echo 'export KUBECONFIG=/etc/rancher/k3s/k3s.yaml' > /etc/profile.d/kubeconfig.sh

install_cloudwatch_agent
log "k3s server is ready"
