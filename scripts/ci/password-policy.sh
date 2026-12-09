#!/usr/bin/env bash
# Fails if the running app accepts a weak password or rejects a strong one for the variant policy
# (min 13 characters, symbol not required).
set -euo pipefail
url=${1:-http://localhost:8000}

check() {
  curl -sf -X POST "$url/api/admin/check-password" -H 'content-type: application/json' \
    -d "{\"password\":\"$1\"}" | jq -r .ok
}

status=0
for pw in password Rehearsal123 rehearsalroom2026 REHEARSALROOM2026 RehearsalRoomAB; do
  if [ "$(check "$pw")" = false ]; then echo "ok   weak rejected:   $pw"; else echo "FAIL weak accepted:   $pw"; status=1; fi
done
for pw in Rehearsal2026Room Practice4Band2026; do
  if [ "$(check "$pw")" = true ]; then echo "ok   strong accepted: $pw"; else echo "FAIL strong rejected: $pw"; status=1; fi
done
exit "$status"
