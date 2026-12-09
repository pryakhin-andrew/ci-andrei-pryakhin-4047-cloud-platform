#!/usr/bin/env bash
# kubectl on the k3s server through SSM, e.g. scripts/k.sh get pods -o wide -n ci-andrei-pryakhin-4047
set -euo pipefail
source "$(dirname "$0")/lib.sh"
kube "$@"
