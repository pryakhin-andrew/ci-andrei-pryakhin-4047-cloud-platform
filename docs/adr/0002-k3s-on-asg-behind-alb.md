# ADR 0002: k3s server plus an agent Auto Scaling group, ALB to Traefik NodePort

## Context
The variant is `k3s-on-autoscaled-vms`. The app tier must span two zones, sit behind a cloud load balancer and scale on two levels.

## Decision
- One k3s server with a fixed private IP (`10.157.10.10`) in `app-us-east-1a`, built from a launch template.
- Agents in an Auto Scaling group (min 2, max 4) over both app subnets. They join at boot with the token from SSM Parameter Store.
- Traefik (bundled with k3s) runs as a NodePort service on `30080`. The ALB target group registers the agent instances on that port and health-checks `/readyz` through the ingress.
- Pod scaling: HPA at 60% CPU. Node scaling: target tracking on average CPU at 50%, a modest target for the steady traffic pattern, below the 60% alarm.

## Alternatives
- EKS: $73 per month for the control plane alone, over the budget.
- k3s ServiceLB on host ports 80/443: works, but the ALB would then need privileged ports on nodes and a wider security group.
- AWS Load Balancer Controller: needs a cloud controller manager on k3s, too many moving parts for this size.

## Consequences
The server carries the taint `CriticalAddonsOnly=true:NoExecute`, so app pods run only on agents: under load an untainted t4g.small server ran out of CPU credits and stopped answering SSM. The control plane is a single VM: if it dies, running pods keep serving but nothing new is scheduled until Terraform rebuilds it. Scale-in terminates agents without draining: for about 30-40 seconds the Services still point at pods on the dead node and a few requests time out (measured in the drills). A timer on the server deletes nodes whose instance is gone. An ASG lifecycle hook that drains the node first would remove the gap.

The variant sets both the HPA target and the CPU alarm to 60%. They measure different things, so both stay as given: the HPA compares pod CPU with the pod request (60% of 100m), the alarm watches the average CPU of the agent VMs and fires only after three minutes in a row above 60%. The Auto Scaling group reacts first, at 50%, so the alarm means that scaling did not keep up.

## Related choices
- CI never talks to the Kubernetes API. GitHub Actions gets short-lived credentials through OIDC, uploads `k8s/` to the bucket and runs `k8s/deploy.sh` on the k3s server with SSM Run Command, so port 6443 stays private.
- All VMs are `t4g.small` (Graviton, free trial hours until 31 Dec 2026), so the image is built for `linux/arm64`. Secrets live in SSM Parameter Store `SecureString` (free) instead of Secrets Manager ($0.40 per secret per month).
