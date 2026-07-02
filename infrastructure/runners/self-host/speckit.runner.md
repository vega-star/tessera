# Self-Hosted GitHub Actions Runner — Speckit

This document is the reference guide for building, configuring, and managing the
self-hosted GitHub Actions runner for local (Docker/kind) and cloud (Kubernetes) deployments.

The **self-hosted runner image** is built from [`runner.dockerfile`](runner.dockerfile),
which extends the general CI/CD runner base image and automatically downloads GitHub Actions
runner binaries during the build.

---

## Quick Reference

| Task | Command |
|------|---------|
| Build runner image | `make runner-build` |
| Start runner (Docker) | `make runner-start GITHUB_URL=<url> RUNNER_TOKEN=<token>` |
| View runner logs | `make runner-logs` |
| Stop runner | `make runner-stop` |
| Deploy to Kubernetes | `helm upgrade --install self-hosted-runner infrastructure/chart --namespace actions-runners --values infrastructure/chart/values-runner.yaml` |
| Get registration token (repo) | GitHub → repo Settings → Actions → Runners → New self-hosted runner |
| Get registration token (org) | GitHub → org Settings → Actions → Runners → New self-hosted runner |

---

## Prerequisites

| Requirement | Minimum version | Notes |
|-------------|-----------------|-------|
| Docker (with Buildx) | 20.10+ | For building the image |
| Git | any | — |
| curl / jq | any | For token generation via API |
| GitHub account | — | Must have **Admin** access to target repo or org |
| *(Cloud only)* kubectl | v1.28+ | For Kubernetes deployments |
| *(Cloud only)* Helm | v3.14+ | For Helm deployments |
| *(Cloud only)* Container registry | — | For pushing runner image to remote clusters |

**Network requirement:** Runner must reach `https://github.com` and `https://api.github.com` on port 443.

---

## Build Process

### Step 1: Build the Base Image

```bash
make build
```

Produces **`self-hosted/general-runner:1.0`** with all CI/CD tools pre-installed.

### Step 2: Build the Self-Hosted Runner Image

```bash
make runner-build
```

Produces **`self-hosted/self-hosted-runner:1.0`**. GitHub Actions runner binaries are
downloaded, SHA256-verified, and installed automatically.

### Upgrade Runner Version

Update the Makefile:

```bash
RUNNER_VERSION    = 2.NEW_VERSION
RUNNER_SHA256     = <hash-from-https://github.com/actions/runner/releases>
```

Then rebuild:

```bash
make runner-rebuild
```

---

## Registration Token

A **time-limited token (valid for 1 hour)** is required to register the runner.

### Get Token (Repository-level)

```bash
# Via GitHub UI
GitHub → your-repo → Settings → Actions → Runners → New self-hosted runner → Copy --token value

# Via GitHub API (requires PAT with `repo` scope)
curl -s -X POST \
  -H "Authorization: Bearer <PAT>" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/repos/<OWNER>/<REPO>/actions/runners/registration-token \
  | jq -r '.token'
```

### Get Token (Organisation-level)

```bash
# Via GitHub API (requires PAT with `admin:org_self_hosted_runners` scope)
curl -s -X POST \
  -H "Authorization: Bearer <PAT>" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/orgs/<ORG>/actions/runners/registration-token \
  | jq -r '.token'
```

---

## Local Setup (Docker)

### Quick Start

```bash
# Build the image
make runner-build

# Get a registration token (see above)

# Start the runner
make runner-start \
  GITHUB_URL=https://github.com/YOUR_ORG/YOUR_REPO \
  RUNNER_TOKEN=<token>

# Verify logs
make runner-logs

# Stop the runner
make runner-stop
```

### URL Format (Critical)

The `GITHUB_URL` determines which token to use:

| URL format | Token source |
|-----------|--------------|
| `https://github.com/YOUR_ORG` | Org Settings → Actions → Runners |
| `https://github.com/YOUR_ORG/YOUR_REPO` | Repo Settings → Actions → Runners |

The entrypoint script validates this on startup and prints error messages if there's a mismatch.

### Manual Docker Command

```bash
docker network create local 2>/dev/null || true
docker run -d \
  --name self-hosted-runner \
  --network local \
  --restart unless-stopped \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e GITHUB_URL=https://github.com/YOUR_ORG/YOUR_REPO \
  -e RUNNER_TOKEN=<token> \
  -e RUNNER_NAME=self-hosted-local \
  -e RUNNER_LABELS=self-hosted,linux,self-hosted \
  self-hosted/self-hosted-runner:1.0
```

The entrypoint script:
1. Validates URL format on startup
2. Registers the runner on first start (checks for `.runner` credential file)
3. Starts listening for jobs
4. On stop (SIGTERM), gracefully deregisters to avoid "Offline" status

---

## Local Setup (Bare-metal / VM)

### Download Binaries

```bash
cd infrastructure/self-host
mkdir -p actions-runner

# Check Makefile for current versions
grep RUNNER_VERSION Makefile
grep RUNNER_SHA256 Makefile

# Download and verify
VERSION=2.334.0
SHA256=048024cd2c848eb6f14d5646d56c13a4def2ae7ee3ad12122bee960c56f3d271
curl -fsSL https://github.com/actions/runner/releases/download/v${VERSION}/actions-runner-linux-x64-${VERSION}.tar.gz -o /tmp/runner.tar.gz
echo "${SHA256}  /tmp/runner.tar.gz" | sha256sum --check --status
tar xzf /tmp/runner.tar.gz -C actions-runner
rm /tmp/runner.tar.gz
```

### Install Dependencies

```bash
cd infrastructure/self-host/actions-runner
sudo ./bin/installdependencies.sh
```

Installs .NET Core runtime and other dependencies required by the runner.

### Register the Runner

```bash
./config.sh \
  --url https://github.com/YOUR_ORG/YOUR_REPO \
  --token <REGISTRATION_TOKEN> \
  --name self-hosted-baremetal \
  --labels self-hosted,linux,self-hosted \
  --unattended
```

### Verify Connection

```bash
./run.sh
# Expected output:
# √ Connected to GitHub
# YYYY-MM-DD HH:MM:SSZ: Listening for Jobs
```

Press `Ctrl+C` once confirmed.

### Install as systemd Service

```bash
# Install
sudo ./svc.sh install

# Start
sudo ./svc.sh start

# Verify
sudo ./svc.sh status

# (Debian/Ubuntu) Suppress needrestart prompts during workflows
echo '$nrconf{override_rc}{qr(^actions\.runner\..+\.service$)} = 0;' \
  | sudo tee /etc/needrestart/conf.d/actions_runner_services.conf
```

Service management:

| Command | Purpose |
|---------|---------|
| `sudo ./svc.sh start` | Start the runner service |
| `sudo ./svc.sh stop` | Stop the runner service |
| `sudo ./svc.sh status` | Check service health |
| `sudo ./svc.sh uninstall` | Remove the service unit |

---

## Cloud Setup (Kubernetes / Helm)

### Build and Push Image

```bash
# Build locally
make runner-build

# For remote registry
docker tag self-hosted/self-hosted-runner:1.0 <REGISTRY>/self-hosted/self-hosted-runner:1.0
docker push <REGISTRY>/self-hosted/self-hosted-runner:1.0

# For kind cluster
kind load docker-image self-hosted/self-hosted-runner:1.0 --name self-hosted-local
```

### Create Registration Token Secret

```bash
# Create namespace
kubectl create namespace actions-runners --dry-run=client -o yaml | kubectl apply -f -

# Create secret with token and URL
kubectl create secret generic runner-token \
  --namespace actions-runners \
  --from-literal=RUNNER_TOKEN=<REGISTRATION_TOKEN> \
  --from-literal=GITHUB_URL=https://github.com/YOUR_ORG/YOUR_REPO
```

**Note:** Registration tokens expire after 1 hour. For long-lived deployments,
use a GitHub App with [actions-runner-controller](https://github.com/actions/actions-runner-controller)
for automatic token refresh.

### Deploy via Helm

Create `infrastructure/chart/values-runner.yaml`:

```yaml
nameOverride: self-hosted-runner

image:
  repository: <REGISTRY>/self-hosted/self-hosted-runner
  tag: "1.0"
  pullPolicy: IfNotPresent

replicaCount: 1

envFrom:
  - secretRef:
      name: runner-token

env:
  - name: RUNNER_NAME
    value: self-hosted-k8s
  - name: RUNNER_LABELS
    value: "self-hosted,linux,self-hosted,kubernetes"
```

Deploy:

```bash
helm upgrade --install self-hosted-runner infrastructure/chart \
  --namespace actions-runners \
  --values infrastructure/chart/values-runner.yaml \
  --wait
```

### Verify Deployment

```bash
# Check pod is running
kubectl get pods -n actions-runners

# View logs
kubectl logs -n actions-runners deploy/self-hosted-runner -f
# Expected: "√ Connected to GitHub … Listening for Jobs"

# Verify in GitHub
# GitHub → repo Settings → Actions → Runners → self-hosted-k8s (Idle)
```

---

## Runner Labels and Targeting

Labels identify and target specific runners. Recommended set:

| Label | Purpose |
|-------|---------|
| `self-hosted` | **Required** — GitHub identifier for non-hosted runners |
| `linux` | OS selector |
| `self-hosted` | Project-specific selector |
| `kubernetes` | *(Cloud only)* — Distinguishes cloud runners from local ones |

### Reference in Workflow

```yaml
jobs:
  build:
    runs-on: [self-hosted, linux, self-hosted]
```

---

## Removing a Runner

### Interactive Removal

```bash
cd infrastructure/self-host/actions-runner
./config.sh remove --token <REGISTRATION_TOKEN>
```

### Via GitHub UI

Settings → Actions → Runners → Select runner → Remove runner

### Kubernetes Cleanup

```bash
helm uninstall self-hosted-runner -n actions-runners
kubectl delete secret runner-token -n actions-runners
```

---

## Security Hardening

- **Private repositories only.** Do not use self-hosted runners with public repos.
  Forks can trigger PRs that execute arbitrary code on your machine.
  See [GitHub security hardening guide](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions).

- **Non-root runner user.** The `general_runner.dockerfile` creates a `runner` user
  and drops root before CMD. Never add `--allow-run-as-root` unless strictly necessary.

- **Docker socket access.** Mounting `/var/run/docker.sock` gives the runner full
  Docker daemon control. Restrict to workflows that genuinely need it, or use rootless
  Docker / Docker-in-Docker sidecar.

- **Token rotation.** Tokens expire after 1 hour. For persistent deployments, use a
  GitHub App with [actions-runner-controller](https://github.com/actions/actions-runner-controller).

- **Network isolation.** Attach runners to a dedicated Docker/Kubernetes network
  (e.g., `local`) and restrict egress to required domains.

- **Secret management.** Never store `RUNNER_TOKEN` in plain text in the repository.
  Use Kubernetes Secrets, Docker secrets, or a secrets manager (Vault, AWS Secrets Manager).

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| `Must not run with sudo` | Running `config.sh` as root without env var | Run as non-root user, or set `RUNNER_ALLOW_RUNASROOT=1` (not recommended) |
| `Dependencies is missing for Dotnet Core 6.0` | Missing native libs | Run `sudo ./bin/installdependencies.sh` |
| Runner shows **Offline** in GitHub | `run.sh` / service stopped | Restart: `sudo ./svc.sh start` or `docker restart self-hosted-runner` |
| `√ Connected to GitHub` then exits immediately | Token already consumed / expired | Generate a fresh registration token and re-run `config.sh` |
| Pod restarts in loop (Kubernetes) | `.runner` file not persisted between restarts | Mount a `PersistentVolumeClaim` at `/actions-runner` |
| Docker builds fail inside runner | Docker socket not mounted | Add `-v /var/run/docker.sock:/var/run/docker.sock` to container or pod spec |
| `ldd not found` | Minimal base image | Install `libc-bin`: `apt-get install -y libc-bin` |

For detailed diagnostics, check log files in `infrastructure/self-host/actions-runner/_diag/`
after the runner has been started.

---

## References

- [GitHub Actions Runner Repository](https://github.com/actions/runner)
- [GitHub Actions Security Hardening Guide](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions)
- [Actions Runner Controller](https://github.com/actions/actions-runner-controller)
- Project Makefiles: `infrastructure/runners/self-host/Makefile`, root `Makefile`
- Dockerfiles: `runner.dockerfile`, `self-hosted/general_runner.dockerfile`
