#!/usr/bin/env bash
# Rolls out a new image tag under constant traffic and counts failed requests, then shows the history.
#   scripts/drills/rolling-update.sh <new-tag>
set -euo pipefail
cd "$(dirname "$0")"
source ../lib.sh

tag=${1:?usage: rolling-update.sh <image-tag>}
./probe.sh 180 > /tmp/rolling-update-probe.log &
probe=$!
sleep 5
../deploy.sh "$tag"
wait "$probe"
cat /tmp/rolling-update-probe.log
kube "-n $NAMESPACE rollout history deployment/app"
echo "rollback: scripts/k.sh -n $NAMESPACE rollout undo deployment/app"
