# ADR 0004: Self-signed certificate imported into ACM

## Context
HTTPS on the load balancer is required. There is no domain for this project.

## Decision
Terraform generates an RSA key and a self-signed certificate for the ALB DNS name (`tls` provider) and imports it into ACM. Port 80 redirects to 443, the listener uses `ELBSecurityPolicy-TLS13-1-2-2021-06`.

## Alternatives
- ACM public certificate: free and trusted, but needs a domain we control for DNS validation.

## Consequences
Traffic is encrypted, but browsers show a warning because no public CA signed the certificate, and `curl`/k6 need `-k`. The private key lives in Terraform state, which is local, ignored by git and kept only on the operator's encrypted laptop. With a domain we would switch to an ACM-issued certificate and remove the key from state.
