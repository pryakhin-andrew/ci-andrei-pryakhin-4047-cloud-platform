#!/bin/bash
# Runs ON the k3s server through SSM Run Command (see scripts/deploy.sh).
set -euo pipefail
IMAGE_TAG=${1:?usage: deploy.sh <image-tag>}
BUNDLE_DIR=$(cd "$(dirname "$0")" && pwd)

set -a
source /etc/platform.env
set +a
export PATH="$PATH:/snap/bin" AWS_DEFAULT_REGION="$REGION" KUBECONFIG=/etc/rancher/k3s/k3s.yaml IMAGE_TAG

param() { aws ssm get-parameter --name "$SSM_PREFIX/$1" --with-decryption --query Parameter.Value --output text; }

set -a
eval "$(param config/deploy)"
set +a

vars='$NAMESPACE $IMAGE_REPO $IMAGE_TAG $REGION $BUCKET $APP_NAME $APP_OWNER $HPA_CPU_TARGET $PASSWORD_MIN_LENGTH $PASSWORD_REQUIRE_SYMBOL $PG_PRIMARY_IP $CLICKHOUSE_IP $LOG_GROUP_K8S'
find "$BUNDLE_DIR" -type f \( -name '*.yaml' -o -name '*.env' \) | while read -r f; do
  envsubst "$vars" < "$f" > "$f.rendered" && mv "$f.rendered" "$f"
done

echo "== addons: Prometheus, Grafana, Fluent Bit"
kubectl apply -k "$BUNDLE_DIR/addons"

secrets=$(mktemp -d -p /dev/shm)
trap 'rm -rf "$secrets"' EXIT
umask 077
printf '%s' "$(param db/app_rw)" > "$secrets/db_password"
printf '%s' "$(param app/secret_key)" > "$secrets/secret_key"
printf '%s' "clickhouse://analytics:$(param db/clickhouse)@clickhouse:8123/campus" > "$secrets/clickhouse_url"
for f in "$secrets"/*; do [ -s "$f" ] || { echo "empty secret $(basename "$f")"; exit 1; }; done

echo "== secrets from SSM Parameter Store"
kubectl apply -f "$BUNDLE_DIR/app/namespace.yaml"
kubectl -n "$NAMESPACE" create secret generic app-secrets --from-file="$secrets" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user=admin --from-literal=admin-password="$(param app/grafana)" \
  --dry-run=client -o yaml | kubectl apply -f -

if ! kubectl -n "$NAMESPACE" get service postgres >/dev/null 2>&1; then
  echo "== database services (first deploy only)"
  kubectl apply -f "$BUNDLE_DIR/databases.yaml"
fi

echo "== app $IMAGE_REPO:$IMAGE_TAG"
kubectl apply -k "$BUNDLE_DIR/app"
if ! kubectl -n "$NAMESPACE" rollout status deployment/app --timeout=300s; then
  echo "rollout did not become ready, readiness probes failed"
  kubectl -n "$NAMESPACE" get pods -o wide
  exit 1
fi
kubectl -n "$NAMESPACE" get pods -o wide
