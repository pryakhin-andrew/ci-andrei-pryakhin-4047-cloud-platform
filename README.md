# Music Rehearsal Rooms on a self-built AWS platform

CSS4005 Cloud Infrastructure Construction, final project. Andrei Pryakhin, resource prefix `ci-andrei-pryakhin-4047`.

The app (`campus-app`, FastAPI) stores rehearsal room bookings. The grade is about the platform around it:
a 3-tier network in two zones, a k3s cluster on autoscaled VMs behind an ALB, a self-hosted PostgreSQL
primary and replica plus ClickHouse, S3 storage, IAM and secrets, CloudWatch monitoring, CI/CD and drills.
Everything is Terraform and can be rebuilt from zero.

Demo video, 4 minutes: [the live platform, an alert firing and resolving, a database failover](https://drive.google.com/file/d/1TFpSWD3S5J-2sjj1U8D8gTSKE4Vp8m88/view?usp=sharing).

## Architecture

```mermaid
flowchart TB
  user((Users)) -->|HTTPS 443, HTTP 80 redirects| alb

  subgraph vpc["VPC 10.157.0.0/16, us-east-1"]
    subgraph a["us-east-1a"]
      pubA["public 10.157.0.0/24<br/>ALB node, NAT Gateway"]
      appA["app 10.157.10.0/24<br/>k3s server 10.157.10.10<br/>k3s agent"]
      dbA["db 10.157.20.0/24<br/>PostgreSQL primary 10.157.20.10<br/>ClickHouse 10.157.20.20"]
    end
    subgraph b["us-east-1b"]
      pubB["public 10.157.1.0/24<br/>ALB node"]
      appB["app 10.157.11.0/24<br/>k3s agent"]
      dbB["db 10.157.21.0/24<br/>PostgreSQL replica 10.157.21.10"]
    end
    alb[ALB + self-signed cert in ACM] -->|NodePort 30080, /readyz| appA & appB
    appA & appB -->|5432, 8123| dbA
    dbA -->|streaming replication| dbB
  end

  appA & appB & dbA & dbB -->|egress| nat[NAT Gateway] --> internet((Internet))
  appA & appB & dbA & dbB -->|gateway endpoint| s3[(S3 ci-andrei-pryakhin-4047-data<br/>items/, backups/, deploy/, bootstrap/)]
  ecr[(ECR ci-andrei-pryakhin-4047-app)] -.->|node role pull| appA & appB
  ssm[(SSM Parameter Store<br/>passwords, k3s token)] -.-> appA & dbA & dbB
  cw[CloudWatch<br/>dashboard, 4 alarms, logs] -.->|SNS email| user
  gh[GitHub Actions] -->|OIDC role| ecr
  gh -->|SSM Run Command| appA
```

| Tier | What runs there | Who can reach it |
|---|---|---|
| public | ALB, NAT Gateway | internet on 80/443 only |
| app | k3s server + agent ASG, Traefik on NodePort 30080 | ALB security group only |
| db | PostgreSQL 18 primary and replica, ClickHouse | k3s nodes security group only, NACL as a second layer |

Decisions and trade-offs are in [docs/adr](docs/adr).

## Variant

| Field | Value | Where it is applied |
|---|---|---|
| theme | Music Rehearsal Rooms | `infra/terraform.tfvars` → `APP_NAME` |
| resource_prefix | ci-andrei-pryakhin-4047 | every resource name, `Project` tag, Kubernetes namespace |
| vpc_cidr | 10.157.0.0/16 | `infra/modules/network` |
| traffic_pattern | steady | ASG target tracking at 50% CPU, k6 constant arrival rate |
| rpo / rto | 1 h / 4 h | hourly `pg_dump` timer, drills print timings against 4 h |
| monthly_budget_usd | 25 | `infra/modules/monitoring/budget.tf` |
| db_engine | postgresql | `infra/vm/postgres.sh` |
| clickhouse_required | yes | `infra/vm/clickhouse.sh`, `CLICKHOUSE_URL` |
| cluster | k3s-on-autoscaled-vms | `infra/modules/cluster` |
| hpa_cpu_target | 60 | `k8s/app/hpa.yaml` (rendered from tfvars) |
| password_min_length / symbol | 13 / no | PostgreSQL `passwordcheck`, app checker, `tests/test_password_policy.py`, CI job |
| alert_cpu_pct / alert_5xx_per_min | 60 / 20 | `infra/modules/monitoring/alarms.tf` |
| backup_retention_days | 14 | S3 lifecycle on `backups/`, DLM snapshots, log retention |

All variant values live in [infra/terraform.tfvars](infra/terraform.tfvars).

## Repository layout

```
app/                     FastAPI app (variant changes: password policy without symbol, presigned downloads)
app/sql/postgres_roles.sql  admin, app_rw, app_ro, replicator and the schema, run on the primary at boot
infra/                   root module and terraform.tfvars
infra/modules/           network, storage, registry, security, cluster, database, logging, monitoring
infra/vm/                startup scripts, uploaded to S3 and run by user data
infra/templates/         the user data template shared by every launch template
k8s/app/                 Deployment, Service, Ingress, HPA, PDB, ConfigMap (kustomize)
k8s/addons/              Prometheus, Grafana, Fluent Bit as k3s HelmChart objects, Grafana dashboard
k8s/databases.yaml       Services + EndpointSlices that point to the DB VMs
k8s/deploy.sh            runs on the k3s server: secrets from SSM, apply, rollout status
scripts/                 deploy, kubectl and SSM session helpers
scripts/drills/          self-healing, zone failure, DB failover, restore, roles, rolling update
loadtest/steady.js       k6 load test
docs/adr/                architecture decision records
```

## Run it

### 0. Tools on your laptop

```bash
brew install --cask session-manager-plugin
```

```bash
brew install k6
```

You also need Docker running, Terraform ≥ 1.10, AWS CLI v2 with the `andrey-admin` profile as default, `jq`.

### 1. Terraform state

State is local in `infra/terraform.tfstate`, ignored by git (`*.tfstate`). It contains the generated passwords, so it stays
only on the operator's laptop with disk encryption (FileVault). A shared S3 backend with locking is the next step for a team.

### 2. Your email for alarms and the budget

```bash
cp infra/local.auto.tfvars.example infra/local.auto.tfvars
```

Edit the email. The file is ignored by git.

### 3. Build the platform

```bash
make tf-init
```

```bash
make plan
```

```bash
time make apply
```

About 5 minutes for Terraform, then 5-8 minutes while the VMs install k3s, PostgreSQL and ClickHouse.
Confirm the SNS subscription email. Follow a VM bootstrap in CloudWatch Logs, group `/ci-andrei-pryakhin-4047/bootstrap`.

Check the cluster:

```bash
scripts/k.sh get nodes -L topology.kubernetes.io/zone
```

### 4. Image and first deploy

```bash
make push
```

```bash
make deploy
```

```bash
curl -k "$(terraform -chdir=infra output -raw app_url)/readyz"
```

`make push` builds `linux/arm64` and tags it with the current commit SHA, so commit first.

### 5. CI/CD

In the GitHub repository settings, **Variables**: `AWS_ROLE_ARN` = `terraform -chdir=infra output -raw github_actions_role_arn`,
`PLATFORM_UP` = `true`. From now on every push to `main` builds, scans, pushes and deploys.
Set `PLATFORM_UP` to `false` while the platform is destroyed. Rollback: **Actions → rollback → Run workflow** with an older SHA,
or `scripts/k.sh -n ci-andrei-pryakhin-4047 rollout undo deployment/app`.

### 6. Look inside

| What | Command |
|---|---|
| kubectl on the server | `scripts/k.sh -n ci-andrei-pryakhin-4047 get pods -o wide` |
| shell on a VM, no SSH | `scripts/session.sh k3s-server`, `scripts/session.sh pg-primary` |
| Grafana (admin, password in SSM `/ci-andrei-pryakhin-4047/app/grafana`) | `make grafana`, then http://localhost:3000 |
| CloudWatch dashboard | `terraform -chdir=infra output -raw dashboard_url` |
| follow one request | Logs Insights saved query `ci-andrei-pryakhin-4047/trace-request-id`, request id from the `x-request-id` response header |

### 7. Drills

| Drill | Command |
|---|---|
| load test, HPA and ASG scale out and in | `make loadtest RATE=80 DURATION=15m`, watch `scripts/k.sh -n ci-andrei-pryakhin-4047 get hpa` |
| rolling update with zero failed requests | `scripts/drills/rolling-update.sh <new-sha>` |
| self-healing: pod kill and VM terminate | `scripts/drills/self-healing.sh` |
| zone failure | `scripts/drills/zone-failure.sh fail us-east-1a`, then `restore us-east-1a` |
| roles and password policy | `scripts/drills/db-roles.sh` |
| backup and restore vs RTO | `scripts/drills/db-restore.sh` |
| DB failover vs RTO and RPO | `scripts/drills/db-failover.sh` |

### 8. Tear down

```bash
make destroy
```

Destroy after every work session: the NAT Gateway, the ALB and public IPv4 bill per hour.

## Cost

AWS Pricing Calculator, us-east-1, on-demand, 730 hours a month, without the free trial.

| Item | Inputs | $/month 24/7 |
|---|---|---|
| EC2 t4g.small: k3s server, 2 agents, 2 PostgreSQL, ClickHouse | 6 | 73.58 |
| NAT Gateway and public IPv4 | 1 NAT with 5 GB, 3 addresses | 44.03 |
| ALB | 1 LCU | 22.27 |
| CloudWatch | 42 metrics, 8 alarm metrics, 1 GB of logs | 13.90 |
| EBS gp3 and daily snapshots of the DB disks | 116 GB | 11.78 |
| ECR | 1 GB | 0.10 |
| **Total** | | **165.66** |

Running 24/7 is far over the $25 cap, so the platform only exists during work sessions: about $0.23 per hour, or about $0.13
while the t4g.small free trial covers the instances (750 hours a month until 31 Dec 2026).
A budget with alerts at 50/80/100% of $25 and a forecast alert is part of Terraform.

## Security notes

- No SSH anywhere: SSM Session Manager only, no key pairs, no port 22 in any security group.
- No access keys: instance roles for VMs, OIDC for GitHub Actions.
- Secrets are `random_password` → SSM `SecureString`. They are also in Terraform state, which is local,
  ignored by git and kept only on the operator's laptop.
- IMDSv2 is required everywhere. k3s nodes use hop limit 2, so pods use the node role: the app pods can
  read and write `items/*` in the bucket and pull their own image. With IRSA-like workload identity
  (not available on plain k3s) each pod would get its own role.
- Accepted scanner findings with reasons: [.trivyignore](.trivyignore).

## Troubleshooting

| Symptom | Check |
|---|---|
| node missing | CloudWatch Logs `/ci-andrei-pryakhin-4047/bootstrap`, or `scripts/session.sh k3s-server` then `sudo journalctl -u k3s` |
| ALB 502/503 | `scripts/k.sh -n ci-andrei-pryakhin-4047 get pods`, target health in the EC2 console, `curl /readyz` |
| `/readyz` 503 | DB: `scripts/session.sh pg-primary`, `sudo systemctl status postgresql@18-main`, `sudo ss -tulpn` |
| deploy failed | output of `scripts/deploy.sh`, `scripts/k.sh -n ci-andrei-pryakhin-4047 describe pod <pod>` |

## What I learned

- A green `terraform apply` does not mean a working platform. VMs booted before the NAT route existed and failed in user data,
  and that only showed up on the second rebuild from zero.
- An alarm that changes state is not a delivered alert. CloudWatch could not publish to the encrypted SNS topic, the alarm
  history looked fine and no email arrived. Check the whole path, not the state.
- Keep workloads off the control plane. Under load the app pods took the k3s server down together with SSM access to it.
- Plain k3s has no cloud controller, so nodes terminated by the Auto Scaling group have to be removed from the cluster by us.
- Drills find what reading the code does not: losing a node without a drain costs 30-40 seconds of partial errors.
