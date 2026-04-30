# Self-Hosted GitHub Actions Runner — Setup Instructions

This document describes how to build and configure a semi-permanent GitHub Actions
self-hosted runner image for the project, both for **local** (Docker/kind)
and **cloud** (Kubernetes) deployments.

The **self-hosted runner image** is built from [`runner.dockerfile`](runner.dockerfile),
which extends [`self-hosted/general-runner:1.0`](../images/general_runner.dockerfile) and
automatically downloads the GitHub Actions runner binaries during the build.

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Build the Runner Image](#2-build-the-runner-image)
3. [Obtain a Registration Token](#3-obtain-a-registration-token)
4. [Local Setup (Docker)](#4-local-setup-docker)
   - 4.1 [Run the container](#41-run-the-container)
   - 4.2 [Register the runner](#42-register-the-runner)
   - 4.3 [Start listening for jobs](#43-start-listening-for-jobs)
   - 4.4 [Persist the runner across restarts](#44-persist-the-runner-across-restarts)
5. [Local Setup (Bare-metal / VM)](#5-local-setup-bare-metal--vm)
   - 5.1 [Install dependencies](#51-install-dependencies)
   - 5.2 [Register the runner](#52-register-the-runner)
   - 5.3 [Install as a systemd service](#53-install-as-a-systemd-service)
6. [Cloud Setup (Kubernetes / Helm)](#6-cloud-setup-kubernetes--helm)
   - 6.1 [Build and push the image](#61-build-and-push-the-image)
   - 6.2 [Create the registration-token secret](#62-create-the-registration-token-secret)
   - 6.3 [Deploy via Helm](#63-deploy-via-helm)
   - 6.4 [Verify the deployment](#64-verify-the-deployment)
7. [Runner Labels and Groups](#7-runner-labels-and-groups)
8. [Removing a Runner](#8-removing-a-runner)
9. [Security Considerations](#9-security-considerations)
10. [Troubleshooting](#10-troubleshooting)

---

## 1. Prerequisites

| Requirement | Minimum version |
|-------------|----------------|
| Docker (with Buildx) | 20.10+ |
| Git | any |
| `curl` / `jq` | any |
| GitHub account with **Admin** access to the target repository or organisation | — |
| *(Cloud only)* kubectl | v1.28+ |
| *(Cloud only)* Helm | v3.14+ |
| *(Cloud only)* A container registry the cluster can pull from | — |

> **Note:** The runner must be able to reach `https://github.com` and
> `https://api.github.com` on port 443.

---

## 2. Build the Self-Hosted Runner Image

First, build the base runner image with all CI tools:

```bash
make build
```

This produces **`self-hosted/general-runner:1.0`** locally.

Then, build the self-hosted runner image:

```bash
make runner-build
```

This produces **`self-hosted/self-hosted-runner:1.0`**. The GitHub Actions runner binaries
are downloaded, SHA256-verified, and dependencies installed automatically during the build.

**To upgrade the runner version**, update both values in the Makefile:

```bash
RUNNER_VERSION    = 2.NEW_VERSION
RUNNER_SHA256     = <new-hash-from-https://github.com/actions/runner/releases>
```

Then rebuild:

```bash
make runner-rebuild
```

---

## 3. Obtain a Registration Token

A time-limited token (valid for **1 hour**) is required by `config.sh` to register
the runner with GitHub Actions.

### Repository-level runner

1. Navigate to **GitHub → your repo → Settings → Actions → Runners**.
2. Click **New self-hosted runner**.
3. Copy the `--token` value shown in the "Configure" step — it looks like
   `AXXXXXXXXXXXXXXXXXXXXXXXXXX`.

Alternatively, via the REST API (requires a PAT with `repo` scope):

```bash
curl -s -X POST \
  -H "Authorization: Bearer <PAT>" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/repos/<OWNER>/<REPO>/actions/runners/registration-token \
  | jq -r '.token'
```

### Organisation-level runner

```bash
curl -s -X POST \
  -H "Authorization: Bearer <PAT>" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/orgs/<ORG>/actions/runners/registration-token \
  | jq -r '.token'
```

---

## 4. Local Setup (Docker)

### Quick Start

```bash
# Build the image first
make runner-build

# Get a registration token:
# GitHub → Settings → Actions → Runners → New self-hosted runner → Copy token

# Start the runner
make runner-start GITHUB_URL=https://github.com/YOUR_ORG/YOUR_REPO RUNNER_TOKEN=<token>

# View logs
make runner-logs

# Stop the runner
make runner-stop
```

### URL Format (Important)

The `GITHUB_URL` shape determines where the token must come from:

| URL | Token location |
|-----|----------------|
| `https://github.com/YOUR_ORG` | Org Settings → Actions → Runners |
| `https://github.com/YOUR_ORG/YOUR_REPO` | Repo Settings → Actions → Runners |

The entrypoint script validates the URL format and prints error messages if there's a mismatch.

### Manual Docker Usage

If you prefer direct `docker run` commands:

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

The entrypoint script built into the image:
1. Validates the URL format on startup
2. Registers the runner on first start (checks for `.runner` credential file)
3. Starts listening for jobs
4. On container stop (SIGTERM), gracefully deregisters so the runner doesn't appear "Offline"

---

## 5. Local Setup (Bare-metal / VM)

Use this approach when running the runner directly on a Linux host or VM.

### 5.1 Download runner binaries

The binaries are already pinned in the `runner.dockerfile`. Download them directly from GitHub:

```bash
cd infrastructure/self-host
mkdir -p actions-runner

# Check current version in Makefile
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

### 5.2 Install dependencies

```bash
cd infrastructure/self-host/actions-runner
sudo ./bin/installdependencies.sh
```

This installs the .NET Core runtime dependencies required by the runner.

### 5.3 Register the runner

```bash
./config.sh \
  --url https://github.com/YOUR_ORG/YOUR_REPO \
  --token <REGISTRATION_TOKEN> \
  --name self-hosted-baremetal \
  --labels self-hosted,linux,self-hosted \
  --unattended
```

Verify the connection (run interactively first):

```bash
./run.sh
# Expected output:
# √ Connected to GitHub
# YYYY-MM-DD HH:MM:SSZ: Listening for Jobs
```

Press `Ctrl+C` once confirmed and proceed to install as a service.

### 5.4 Install as a systemd service

```bash
# Install the service unit
sudo ./svc.sh install

# Start the service
sudo ./svc.sh start

# Verify it is running
sudo ./svc.sh status

# Enable restart on Debian/Ubuntu (suppress needrestart prompts during workflows)
echo '$nrconf{override_rc}{qr(^actions\.runner\..+\.service$)} = 0;' \
  | sudo tee /etc/needrestart/conf.d/actions_runner_services.conf
```

Service management reference:

| Command | Purpose |
|---------|---------|
| `sudo ./svc.sh start` | Start the runner service |
| `sudo ./svc.sh stop` | Stop the runner service |
| `sudo ./svc.sh status` | Check service health |
| `sudo ./svc.sh uninstall` | Remove the service unit |

The service uses `bin/runsvc.sh` as its entry point and is templated from
`bin/actions.runner.service.template`.

---

## 6. Cloud Setup (Kubernetes / Helm)

> This section assumes a cluster is already running (e.g., provisioned by
> `infrastructure/local/main.tf` with kind, or a remote cluster).

The runner runs as a `Deployment` so Kubernetes can restart it automatically if
the pod is evicted or the node is lost — making it **semi-permanent**.

### 6.1 Build and push the image

```bash
# Build the self-hosted runner image
make runner-build

# For a remote registry:
docker tag self-hosted/self-hosted-runner:1.0 <REGISTRY>/self-hosted/self-hosted-runner:1.0
docker push <REGISTRY>/self-hosted/self-hosted-runner:1.0
```

For a local kind cluster, load directly:

```bash
kind load docker-image self-hosted/self-hosted-runner:1.0 --name self-hosted-local
```

### 6.2 Create the registration-token secret

Store the registration token as a Kubernetes Secret so the pod can consume it
without baking it into the image or Helm values.

```bash
kubectl create namespace actions-runners --dry-run=client -o yaml | kubectl apply -f -

kubectl create secret generic runner-token \
  --namespace actions-runners \
  --from-literal=RUNNER_TOKEN=<REGISTRATION_TOKEN> \
  --from-literal=GITHUB_URL=https://github.com/YOUR_ORG/YOUR_REPO
```

> Rotate this secret before the token expires (1 hour). For long-lived
> deployments use a GitHub App instead of a PAT/registration token and a
> controller such as [actions-runner-controller](https://github.com/actions/actions-runner-controller).

### 6.3 Deploy via Helm

A minimal Helm `values.yaml` override for the runner deployment:

```yaml
# infrastructure/chart/values-runner.yaml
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

### 6.4 Verify the deployment

```bash
# Pod is running
kubectl get pods -n actions-runners

# Runner logs
kubectl logs -n actions-runners deploy/self-hosted-runner -f
# Expected: "√ Connected to GitHub … Listening for Jobs"

# Runner appears in GitHub
# GitHub → repo Settings → Actions → Runners → self-hosted-k8s (Idle)
```

---

## 7. Runner Labels and Groups

Labels are used to target workflows at specific runners. The recommended set for
this project is:

| Label | Purpose |
|-------|---------|
| `self-hosted` | Required by GitHub to identify non-hosted runners |
| `linux` | OS selector |
| `self-hosted` | Project-specific selector |
| `kubernetes` | *(Cloud only)* Distinguishes cloud runners from local ones |

Reference a self-hosted runner in a workflow:

```yaml
jobs:
  build:
    runs-on: [self-hosted, linux, self-hosted]
```

---

## 8. Removing a Runner

### Interactive removal

```bash
cd infrastructure/self-host/actions-runner
./config.sh remove --token <REGISTRATION_TOKEN>
```

### Via the GitHub UI

Navigate to **Settings → Actions → Runners**, select the runner, and click
**Remove runner**.

### Kubernetes cleanup

```bash
helm uninstall self-hosted-runner -n actions-runners
kubectl delete secret runner-token -n actions-runners
```

---

## 9. Security Considerations

- **Private repositories only.** Self-hosted runners should not be used with
  public repositories — a fork can trigger a PR that executes arbitrary code on
  your machine. See the [GitHub security hardening guide](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions).
- **Non-root runner user.** The `general_runner.dockerfile` creates a
  `runner` user and drops root before `CMD`. Never add `--allow-run-as-root`
  unless strictly necessary.
- **Docker socket access.** Mounting `/var/run/docker.sock` gives the runner
  full Docker daemon control. Restrict this to workflows that genuinely need it,
  or use rootless Docker / a Docker-in-Docker sidecar.
- **Token rotation.** Registration tokens expire after 1 hour. For persistent
  deployments, use a GitHub App with the
  [actions-runner-controller](https://github.com/actions/actions-runner-controller)
  to handle automatic token refresh.
- **Network isolation.** Attach runners to a dedicated Docker/Kubernetes network
  (`local` in this repo) and restrict egress to only the domains required by
  your workflows.
- **Secret management.** Never store `RUNNER_TOKEN` in plain text in the
  repository. Use Kubernetes Secrets, Docker secrets, or a secrets manager
  (Vault, AWS Secrets Manager, etc.).

---

## 10. Troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| `Must not run with sudo` | Running `config.sh` as root without the env var | Run as a non-root user, or set `RUNNER_ALLOW_RUNASROOT=1` (not recommended) |
| `Dependencies is missing for Dotnet Core 6.0` | Missing native libs | Run `sudo ./bin/installdependencies.sh` |
| Runner shows **Offline** in GitHub | `run.sh` / service stopped | Restart the service: `sudo ./svc.sh start` or `docker restart self-hosted-runner` |
| `√ Connected to GitHub` then immediately exits | Token already consumed / expired | Generate a fresh registration token and re-run `config.sh` |
| Pod restarts in a loop in Kubernetes | `.runner` file not persisted between restarts | Mount a `PersistentVolumeClaim` at `/actions-runner` to survive pod restarts |
| Docker builds fail inside the runner | Docker socket not mounted | Add `-v /var/run/docker.sock:/var/run/docker.sock` to the container or pod spec |
| `ldd not found` | Minimal base image | Install `libc-bin`: `apt-get install -y libc-bin` |

For detailed runner diagnostics, check the log files written to
`infrastructure/self-host/actions-runner/_diag/` after the runner has been started.
