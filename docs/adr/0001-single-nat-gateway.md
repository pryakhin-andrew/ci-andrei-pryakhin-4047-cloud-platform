# ADR 0001: One NAT Gateway for both zones

## Context
App and DB subnets are private in two zones. They need egress for ECR, SSM, CloudWatch, apt and the k3s installer. The monthly budget cap is $25.

## Decision
One NAT Gateway in `public-us-east-1a`. One private route table, shared by the app and db subnets of both zones, points to it. An S3 gateway endpoint carries backups, attachments and bootstrap scripts without NAT.

## Alternatives
- A NAT Gateway per zone: survives a zone failure, costs about $33 more per month.
- A NAT instance: cheaper, but it is one more VM to patch and monitor.

## Consequences
If only the NAT Gateway fails, users notice nothing: traffic comes in through the ALB and S3 has its own endpoint. Nodes lose internet egress, so new image pulls and SSM sessions fail until it is back.

If the whole `us-east-1a` fails, the site stops working. The primary database and the k3s server are in the same zone as the NAT. The replica in `us-east-1b` keeps the data, but `scripts/drills/db-failover.sh` cannot run because it needs SSM and the k3s server. Recovery starts with a NAT and a k3s server in `us-east-1b`, then the replica is promoted and the app is deployed again. This case was not tested.

Acceptable for a course platform. In production we would run one NAT per zone and three k3s servers across zones.
