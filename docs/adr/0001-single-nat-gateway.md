# ADR 0001: One NAT Gateway for both zones

## Context
App and DB subnets are private in two zones. They need egress for ECR, SSM, CloudWatch, apt and the k3s installer. The monthly budget cap is $25.

## Decision
One NAT Gateway in `public-us-east-1a`. One private route table, shared by the app and db subnets of both zones, points to it. An S3 gateway endpoint carries backups, attachments and bootstrap scripts without NAT.

## Alternatives
- A NAT Gateway per zone: survives a zone failure, costs about $33 more per month.
- A NAT instance: cheaper, but it is one more VM to patch and monitor.

## Consequences
If `us-east-1a` fails, nodes in `us-east-1b` keep serving traffic (the ALB is in both zones, pods are already pulled) but lose internet egress: new image pulls and SSM sessions fail until the zone is back. Acceptable for a course platform; in production we would run one NAT per zone.
