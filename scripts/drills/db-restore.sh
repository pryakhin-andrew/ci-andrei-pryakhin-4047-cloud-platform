#!/usr/bin/env bash
# Takes a fresh backup, restores it into campus_restore on the primary and times it against the RTO.
set -euo pipefail
source "$(dirname "$0")/../lib.sh"

primary=$(instance_id pg-primary)
echo "== backup now"
remote "$primary" "systemctl start pg-backup.service && journalctl -u pg-backup.service -n 3 --no-pager"
echo "== restore test"
remote "$primary" "/opt/platform/pg-restore-test.sh"
