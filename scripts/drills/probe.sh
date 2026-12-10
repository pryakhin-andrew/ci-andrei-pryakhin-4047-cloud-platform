#!/usr/bin/env bash
# Hits the app through the ALB about once a second and reports every non-200 answer.
#   scripts/drills/probe.sh [seconds]
set -euo pipefail
source "$(dirname "$0")/../lib.sh"

duration=${1:-120}
url=$(alb_url)
total=0
failed=0
end=$((SECONDS + duration))
echo "probing $url for ${duration}s"
while [ "$SECONDS" -lt "$end" ]; do
  code=$(curl -sk -o /dev/null -m 5 -w '%{http_code}' "$url/api/items?limit=1" || true)
  total=$((total + 1))
  if [ "$code" != 200 ]; then
    failed=$((failed + 1))
    echo "$(date +%T) HTTP $code"
  fi
  sleep 0.2
done
echo "probe summary: $total requests, $failed failed"
