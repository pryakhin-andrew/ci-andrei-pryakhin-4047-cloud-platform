#!/bin/bash
set -euo pipefail
export AWS_DEFAULT_REGION="$REGION"

if [ "$(psql -tAc 'SELECT pg_is_in_recovery()')" = "t" ]; then
  echo "this node is a standby, the primary takes the backup"
  exit 0
fi

key="backups/postgres/campus-$(date -u +%Y%m%dT%H%M%SZ).dump"
pg_dump -Fc campus | aws s3 cp - "s3://$BUCKET/$key" --only-show-errors
echo "backup uploaded to s3://$BUCKET/$key"
