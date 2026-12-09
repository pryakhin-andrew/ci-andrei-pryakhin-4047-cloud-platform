#!/usr/bin/env bash
# Interactive shell (no SSH) or port forwarding through SSM Session Manager.
#   scripts/session.sh k3s-server            shell on the server, then: sudo -i; kubectl get nodes
#   scripts/session.sh pg-primary
#   scripts/session.sh grafana               Grafana on http://localhost:3000
set -euo pipefail
source "$(dirname "$0")/lib.sh"

case ${1:-k3s-server} in
  grafana)
    aws ssm start-session --target "$(instance_id k3s-server)" \
      --document-name AWS-StartPortForwardingSession --parameters portNumber=30300,localPortNumber=3000 ;;
  *)
    aws ssm start-session --target "$(instance_id "$1")" ;;
esac
