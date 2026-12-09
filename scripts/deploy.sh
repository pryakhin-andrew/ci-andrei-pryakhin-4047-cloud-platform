#!/usr/bin/env bash
# Deploy an image tag: upload the manifests bundle to S3, then run k8s/deploy.sh on the k3s server via SSM.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

TAG=${1:?usage: scripts/deploy.sh <image-tag>}
SERVER=$(instance_id k3s-server)
[ -n "$SERVER" ] && [ "$SERVER" != None ] || { echo "k3s server not found, is the platform up?"; exit 1; }

aws s3 sync k8s/ "s3://$BUCKET/deploy/$TAG/" --delete --only-show-errors
echo "deploying $TAG through SSM on $SERVER"
remote "$SERVER" "set -e; export PATH=\$PATH:/snap/bin; d=\$(mktemp -d); aws s3 cp --recursive --only-show-errors s3://$BUCKET/deploy/$TAG/ \$d; bash \$d/deploy.sh $TAG; rm -rf \$d" 900
