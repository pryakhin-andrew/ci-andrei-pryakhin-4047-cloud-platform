#!/bin/bash
set -euo pipefail
export AWS_DEFAULT_REGION="$REGION"

q() { psql -d campus -tAc "$1"; }

role=primary
[ "$(q 'SELECT pg_is_in_recovery()')" = "t" ] && role=replica

metrics=("MetricName=Connections,Unit=Count,Value=$(q "SELECT count(*) FROM pg_stat_activity WHERE datname = 'campus'"),Dimensions=[{Name=Cluster,Value=campus},{Name=Role,Value=$role}]")

if [ "$role" = primary ]; then
  lag=$(q "SELECT COALESCE(MAX(EXTRACT(EPOCH FROM replay_lag)), 0) FROM pg_stat_replication")
  replicas=$(q "SELECT count(*) FROM pg_stat_replication WHERE state = 'streaming'")
  metrics+=("MetricName=ReplicationLagSeconds,Unit=Seconds,Value=$lag,Dimensions=[{Name=Cluster,Value=campus}]")
  metrics+=("MetricName=ConnectedReplicas,Unit=Count,Value=$replicas,Dimensions=[{Name=Cluster,Value=campus}]")
fi

aws cloudwatch put-metric-data --namespace "$METRIC_NAMESPACE" --metric-data "${metrics[@]}"
