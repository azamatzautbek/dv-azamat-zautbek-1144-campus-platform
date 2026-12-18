# ADR 0005 — CI → AWS with GitHub OIDC, deploy through SSM Run Command

- Status: accepted (2026-12-19)

## Decision
- GitHub Actions assumes `dv-azamat-zautbek-1144-github-actions` through **OIDC**; the trust policy only
  accepts this repo's `main`, `v*` tags and its Environments. **No AWS keys in GitHub secrets.**
- The role can push to the one ECR repository and run `AWS-RunShellScript` on the k3s server instance only.
- CD runs `ops/deploy.sh <sha|tag>` on the server via **SSM Run Command**: the Kubernetes API (6443)
  and SSH (22) are never opened to the internet.
- `main` → environment `staging` (no approval), tag `v*` → environment `prod` (**required reviewer**).
  Both deploy to the same cluster (one environment is enough for this project; documented limitation).

## Alternatives
- Exposing 6443 to GitHub runner IP ranges: large, changing ranges, API on the internet.
- Self-hosted runner on the VM: extra service to maintain; only needed in AWS Academy Learner Lab.

## Consequences
+ Short-lived credentials (1 h) per job, scoped to what CD needs.
− Deploy output arrives through SSM (`ops/remote.sh` polls it), a few seconds slower than kubectl.
