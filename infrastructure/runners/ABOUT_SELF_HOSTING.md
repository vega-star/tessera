# Self-Hosted GitHub Actions Runners — Solution Overview

This document provides a high-level overview of the two self-hosted runner solutions available
in this repository: **Single Self-Hosted Runners** and **Actions Runner Controller (ARC)**.
Choose the approach that fits your deployment model and scale requirements.

---

## Solution Comparison

| Aspect | Single Self-Hosted | ARC (Enterprise) |
|--------|-------------------|------------------|
| **Deployment model** | Docker container or systemd service | Kubernetes Deployment with auto-scaling |
| **Scalability** | Manual (one runner per instance) | Automatic (scales with job queue) |
| **High availability** | Manual restart on failure | Kubernetes handles pod restart/reschedule |
| **Multi-runner pools** | Single pool per host | Multiple pools via `runner_pools` map |
| **Cluster requirement** | None (Docker or bare-metal) | Kubernetes cluster required |
| **Setup complexity** | Simple (5-10 minutes) | Moderate (Terraform + Helm) |
| **Use case** | Single CI pipeline, local development, testing | Enterprise CI/CD, multi-project matrix builds |
| **Enterprise-ready** | ❌ No | ✅ Yes (with GitHub App) |

---

## Option 1: Single Self-Hosted Runner

A **single runner instance** deployed as a Docker container or systemd service on a local machine,
VM, or bare-metal host. Ideal for development, testing, and small-scale CI/CD pipelines.

### Features

- ✅ Simple setup (no orchestration required)
- ✅ Works on Docker, VMs, or bare-metal
- ✅ Can target private repositories only
- ⚠️ Manual scaling (must create new instances for more runners)
- ⚠️ No automatic restart on failure (requires systemd or Docker restart policy)

### Quick Setup

```bash
# 1. Build the image
make runner-build

# 2. Get registration token from GitHub

# 3. Start the runner (Docker)
make runner-start \
  GITHUB_URL=https://github.com/YOUR_ORG/YOUR_REPO \
  RUNNER_TOKEN=<token>
```

### When to Use

- Single CI pipeline or monorepo
- Local development and testing
- Fewer than 5 concurrent workflows
- No Kubernetes cluster available
- Testing the runner before enterprise deployment

### Documentation

→ See [infrastructure/runners/self-host/speckit.runner.md](self-host/speckit.runner.md) for detailed setup instructions.

---

## Option 2: Actions Runner Controller (ARC)

**Actions Runner Controller** is GitHub's native Kubernetes-based autoscaler for self-hosted runners.
ARC automatically scales the runner fleet based on job queue depth and supports multiple runner pools.

This repository provides **two ARC modules**:

### 2.1 ARC Local (Development / Testing)

Deploy ARC to a **local kind cluster** for development and testing.

```bash
cd infrastructure/runners/arc
terraform init
terraform plan -var-file=local.tfvars
terraform apply -var-file=local.tfvars
```

**Use case:**
- Local testing of ARC configuration
- Small team workflows
- CI/CD pipeline development before enterprise rollout

### 2.2 ARC Enterprise (Production)

Deploy ARC to a **remote or self-hosted Kubernetes cluster** in an enterprise environment.

```bash
# Copy and configure secrets
cp enterprise.tfvars.example enterprise.tfvars
cp secrets.tfvars.example secrets.tfvars

# Edit secrets.tfvars with your GitHub App credentials and token
nano secrets.tfvars

# Deploy
terraform init
terraform plan -var-file=enterprise.tfvars -var-file=secrets.tfvars
terraform apply -var-file=enterprise.tfvars -var-file=secrets.tfvars
```

**Features:**
- ✅ Automatic scaling (creates/destroys runners as jobs arrive)
- ✅ Multiple runner pools (via `runner_pools` map)
- ✅ GitHub App integration (no token expiration)
- ✅ Helm chart caching and image pre-loading
- ✅ Production-grade observability and diagnostics
- ✅ Persistent storage for runner credentials

**Use case:**
- Enterprise CI/CD at scale
- Multi-project matrix builds
- Cost optimization (pay-per-runner-minute)
- High availability and resilience

### ARC Benefits

| Benefit | Details |
|---------|---------|
| **Auto-scaling** | Runners spin up automatically when jobs queue, shut down when idle |
| **Multiple pools** | Run different job types on specialized runner configurations |
| **GitHub App** | Use GitHub App auth instead of personal tokens (no expiration) |
| **Cost-efficient** | Only pay for compute when runners are actually processing jobs |
| **Fault-tolerant** | Kubernetes reschedules failed pods automatically |
| **Enterprise-grade** | Production support from GitHub and Kubernetes ecosystem |

### Documentation

→ See [infrastructure/runners/arc/speckit.arc.md](arc/speckit.arc.md) for detailed setup instructions.

---

## Decision Tree

```
Do you have a Kubernetes cluster?
│
├─ NO  →  Use Single Self-Hosted Runner
│         └─ Simple, works on Docker / VMs / bare-metal
│
└─ YES →  Do you need auto-scaling and multiple pools?
          │
          ├─ NO  →  Single Self-Hosted Runner (optional)
          │         └─ Still valid for small teams
          │
          └─ YES →  Use Actions Runner Controller (ARC)
                    └─ Set up local ARC first for testing
                    └─ Then deploy enterprise ARC to prod cluster
```

---

## Security Considerations

Both solutions require the same security hardening:

- **Private repositories only.** Never use self-hosted runners with public repos.
- **Non-root runner user.** Both images drop to non-root before running.
- **Docker socket access.** Mount `/var/run/docker.sock` only if workflows genuinely need it.
- **Secret management.** Store tokens in Kubernetes Secrets, Docker secrets, or a secrets manager.
- **Network isolation.** Attach runners to a dedicated network and restrict egress.
- **Token rotation.** Single runners: tokens expire after 1 hour (refresh as needed).
  ARC: Use GitHub App for automatic token management.

→ See [security hardening section](self-host/speckit.runner.md#security-hardening) in the Self-Hosted speckit.

---

## Deployment Checklist

### Single Self-Hosted Runner

- [ ] Build the runner image: `make runner-build`
- [ ] Get registration token from GitHub
- [ ] Choose deployment: Docker, systemd, or bare-metal
- [ ] Start the runner with `make runner-start` or `./config.sh`
- [ ] Verify in GitHub: Settings → Actions → Runners → (Status: Idle)
- [ ] Test a workflow job

### ARC Enterprise

- [ ] Create GitHub App with runner permissions
- [ ] Configure `secrets.tfvars` with GitHub App credentials
- [ ] Configure `enterprise.tfvars` with cluster details
- [ ] Deploy with Terraform: `terraform apply`
- [ ] Verify deployment: `kubectl get pods -n actions-runners`
- [ ] Test a workflow job to trigger auto-scaling
- [ ] Configure `runner_pools` map for specialized job types

---

## Quick Navigation

| Solution | Documentation | Key Files |
|----------|---------------|-----------|
| **Single Self-Hosted** | [speckit.runner.md](self-host/speckit.runner.md) | `self-host/runner.dockerfile`, `runner-entrypoint.sh` |
| **ARC (Local)** | [speckit.arc.md](arc/speckit.arc.md) | `arc/local.tfvars`, `arc/main.tf` |
| **ARC (Enterprise)** | [speckit.arc.md](arc/speckit.arc.md) | `arc/enterprise.tfvars`, `arc/secrets.tfvars` |

---

## Support and Troubleshooting

For solution-specific diagnostics:

**Single Self-Hosted:**
- Docker logs: `make runner-logs`
- systemd logs: `sudo journalctl -u actions.runner.* -f`
- Diagnostics folder: `infrastructure/self-host/actions-runner/_diag/`

**ARC:**
- Diagnostics command: `make arc-local-debug` or `make arc-local-events`
- ARC controller logs: `kubectl logs -n arc-systems -f deploy/arc-controller`
- Runner pod logs: `kubectl logs -n actions-runners -f <pod-name>`

---

## Next Steps

1. **Read** the overview above and identify which solution fits your needs
2. **Review** the relevant speckit:
   - [infrastructure/runners/self-host/speckit.runner.md](self-host/speckit.runner.md)
   - [infrastructure/runners/arc/speckit.arc.md](arc/speckit.arc.md)
3. **Deploy** your chosen solution using the step-by-step guides
4. **Test** by running a workflow that targets the runner
5. **Monitor** via GitHub UI or `kubectl` (ARC only)

For questions or issues, refer to the **Troubleshooting** section in the relevant speckit.
