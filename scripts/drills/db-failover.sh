#!/usr/bin/env bash
# Stops the primary, promotes the replica, repoints the app and measures downtime against the RTO.
set -euo pipefail
cd "$(dirname "$0")"
source ../lib.sh

url=$(alb_url)
primary=$(instance_id pg-primary)
replica=$(instance_id pg-replica)
replica_ip=$(aws ec2 describe-instances --instance-ids "$replica" --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text)
write() { curl -sk -o /dev/null -m 5 -w '%{http_code}' -X POST "$url/api/items" -H 'content-type: application/json' -d "{\"title\":\"$1\"}" || true; }

marker="before failover $(date -u +%FT%TZ)"
echo "== 0. marker row: $(write "$marker")"
sleep 5

start=$(date +%s)
echo "== 1. stop the primary $primary"
aws ec2 stop-instances --instance-ids "$primary" >/dev/null
aws ec2 wait instance-stopped --instance-ids "$primary"

echo "== 2. promote the replica $replica ($replica_ip)"
remote "$replica" "pg_ctlcluster 18 main promote && sleep 3 && runuser -u postgres -- psql -tAc 'SELECT pg_is_in_recovery()'"

echo "== 3. repoint the postgres service to the new primary"
kube "-n $NAMESPACE patch endpointslice postgres-primary --type=json -p='[{\"op\":\"replace\",\"path\":\"/endpoints/0/addresses/0\",\"value\":\"$replica_ip\"}]'"

echo "== 4. wait for the first successful write"
until [ "$(write "after failover")" = 201 ]; do sleep 2; done
downtime=$(( $(date +%s) - start ))

echo "== 5. check the marker survived"
found=$(remote "$replica" "runuser -u postgres -- psql -d campus -tAc \"SELECT count(*) FROM items WHERE title = '$marker'\"")
if [ "$found" = 1 ]; then lost=no; else lost=yes; fi

echo "write downtime: ${downtime}s, RTO 240 min = 14400s"
echo "marker row lost: $lost, RPO 60 min"
echo "the old primary stays stopped; rebuild it as a replica with: terraform apply -replace='module.database.aws_instance.postgres[\"primary\"]'"
