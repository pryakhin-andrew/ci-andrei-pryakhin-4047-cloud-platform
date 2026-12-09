#!/bin/bash
set -euo pipefail
source /opt/platform/common.sh

start=$(date +%s)
latest=$(aws s3 ls "s3://$BUCKET/backups/postgres/" | sort | tail -1 | awk '{print $4}')
[ -n "$latest" ] || { echo "no backups in s3://$BUCKET/backups/postgres/"; exit 1; }

dump=$(mktemp /tmp/restore-XXXX.dump)
trap 'rm -f "$dump"' EXIT
aws s3 cp "s3://$BUCKET/backups/postgres/$latest" "$dump" --only-show-errors
chown postgres "$dump"

runuser -u postgres -- dropdb --if-exists campus_restore
runuser -u postgres -- createdb -O admin campus_restore
runuser -u postgres -- pg_restore --no-owner --role=admin -d campus_restore "$dump"

live=$(runuser -u postgres -- psql -d campus -tAc "SELECT count(*) FROM items")
restored=$(runuser -u postgres -- psql -d campus_restore -tAc "SELECT count(*) FROM items")
elapsed=$(( $(date +%s) - start ))

echo "backup file:        $latest"
echo "rows in campus:     $live"
echo "rows restored:      $restored"
echo "latest restored:    $(runuser -u postgres -- psql -d campus_restore -tAc "SELECT id, title, created_at FROM items ORDER BY id DESC LIMIT 1")"
echo "restore duration:   ${elapsed}s (RTO ${RTO_MINUTES} min = $((RTO_MINUTES * 60))s)"
