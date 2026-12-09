# ADR 0003: Self-hosted PostgreSQL 18, async streaming replica, manual failover

## Context
RDS is not allowed. RPO is 1 hour, RTO is 4 hours. The password policy must be enforced by the database (min 13 characters).

## Decision
- PostgreSQL 18 from the PGDG repository on two VMs: primary in `db-us-east-1a`, replica in `db-us-east-1b`, each with its own encrypted EBS data volume.
- Asynchronous streaming replication (`pg_basebackup -R`).
- `passwordcheck` with `passwordcheck.min_password_length = 13` (new in PostgreSQL 18).
- Hourly `pg_dump` to S3 (meets RPO 1 h even after logical corruption), DLM daily snapshots of data volumes, both kept 14 days.
- The app reaches the database through a selector-less Kubernetes Service `postgres` and an EndpointSlice with the primary IP. Failover = promote the replica and patch the EndpointSlice (`scripts/drills/db-failover.sh`).

## Alternatives
- Synchronous replication: zero data loss, but writes stop when the replica is down.
- Patroni with etcd: automatic failover, but three more components to run and explain.
- Route 53 private record for the primary: also works, costs $0.50 per month and has DNS TTL caching.

## Consequences
Failover is manual and takes about a minute of write downtime, far inside the RTO. Async replication can lose the last transactions on a crash; in practice the replica lag is under a second, far inside the RPO. The stopped old primary must be rebuilt as a replica.
