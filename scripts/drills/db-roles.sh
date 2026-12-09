#!/usr/bin/env bash
# Denied actions per role, weak passwords rejected by PostgreSQL and by the app checker.
set -euo pipefail
source "$(dirname "$0")/../lib.sh"

remote "$(instance_id pg-primary)" "/opt/platform/pg-roles-check.sh"

url=$(alb_url)
echo "== app checker /api/admin/check-password (min 13, symbol not required)"
for pw in Rehearsal123 rehearsalrooms Rehearsal2026Room; do
  printf '%-20s ' "$pw"
  curl -sk -X POST "$url/api/admin/check-password" -H 'content-type: application/json' -d "{\"password\":\"$pw\"}"
  echo
done
