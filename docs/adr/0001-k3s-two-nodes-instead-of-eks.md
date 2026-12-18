# ADR 0001 — k3s on two EC2 VMs instead of EKS

- Status: accepted (2026-12-19)
- Variant: `cluster = managed-k8s-if-credits`

## Context
The variant allows a managed cluster (EKS) if credits allow, otherwise the fallback is `k3s-2-nodes`.
The project runs on a personal AWS account with limited credits and has to be destroyed and re-created
for the reproducibility proof.

## Decision
Run **k3s on two EC2 t3.medium VMs** provisioned by Terraform: a server in the public subnet
(control plane + Traefik ingress + monitoring) and an agent in the private subnet (databases + app replicas).
Fallback to `k3s-2-nodes` as the assignment allows; the node failure drill still applies.

## Alternatives
- **EKS with 2 managed nodes**: control plane alone is $0.10/h (~$73/month) plus nodes and a load
  balancer; cluster creation takes 15+ minutes, which slows down destroy/apply.
- **k3s on 1 node**: cheaper, but no real node failure drill and the database would share the public node.

## Consequences
+ About 3× cheaper, cluster ready ~3 minutes after `terraform apply`, Traefik and metrics-server built in.
+ The database node has no public IP at all.
− We operate the control plane ourselves (single server = single point of failure for the API; workloads keep running).
− No managed upgrades; k3s version is pinned in Terraform (`k3s_version`).
