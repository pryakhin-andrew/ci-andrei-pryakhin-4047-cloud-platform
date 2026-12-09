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

cat > /etc/systemd/system/k3s-node-gc.service <<'UNIT'
[Unit]
Description=Delete k3s nodes whose EC2 instance is gone
After=k3s.service

[Service]
Type=oneshot
ExecStart=/opt/platform/k3s-node-gc.sh
UNIT
cat > /etc/systemd/system/k3s-node-gc.timer <<'UNIT'
[Unit]
Description=Run k3s-node-gc every minute

[Timer]
OnBootSec=120
OnUnitActiveSec=60

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now k3s-node-gc.timer

install_cloudwatch_agent
log "k3s server is ready"
