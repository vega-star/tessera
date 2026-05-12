# ARC — Actions Runner Controller (Enterprise / Self-Hosted Kubernetes)

This directory deploys the [ARC v2 (scale sets)](https://github.com/actions/actions-runner-controller)
controller and a runner scale set onto **any Kubernetes cluster** you have
kubectl access to. It is the enterprise counterpart of `local-arc/`, which
targets the local kind cluster.

---

## Architecture position

```
infrastructure/
├── local/          ← kind cluster + Helm workload (local only)
├── local-arc/      ← ARC on the local kind cluster (testing)
├── self-host/      ← static Docker self-hosted runner
└── arc/            ← ARC on a real Kubernetes cluster            ◀ here
```

| Concern | `local-arc` | `arc` |
|---|---|---|
| Target cluster | kind (local) | Any kubeconfig context |
| Auth | PAT only | PAT **or** GitHub App |
| Runner image | `ghcr.io/actions/runner:latest` | Configurable |
| Makefile entry | `make arc-*` | `make arc-ent-*` |

---

## Prerequisites

| Requirement | Details |
|---|---|
| Kubernetes cluster | EKS, AKS, GKE, or any CNCF-conformant cluster |
| kubectl | Configured with the target context |
| Helm | v3.14+ |
| Terraform | >= 1.7.0 |
| GitHub credentials | PAT (simple) or GitHub App (recommended for org runners) |

---

## Authentication

### Option A — Personal Access Token (PAT)

Suitable for repository-scoped runners or quick experiments.

Required PAT scopes:

| Runner scope | PAT scope |
|---|---|
| Repository | `repo` |
| Organisation | `manage_runners:org` |

```sh
export TF_VAR_github_token=ghp_xxxxxxxxxxxxxxxxxxxx
```

Keep `auth_type = "pat"` in `.tfvars` (the default).

### Option B — GitHub App (recommended for organisations)

1. Create a GitHub App with the **Actions — Read & Write** permission.
2. Install it on the target organisation or repository.
3. Generate a private key and note the App ID and Installation ID.

```sh
export TF_VAR_github_app_private_key="$(cat /path/to/private-key.pem)"
```

Set in `.tfvars`:
```hcl
auth_type                  = "app"
github_app_id              = "123456"
github_app_installation_id = "78901234"
```

---

## Quick start

1. Create a `.tfvars` file (never commit secrets):
   ```hcl
   github_config_url     = "https://github.com/vega-star"
   arc_version           = "0.9.3"
   arc_namespace         = "arc-systems"
   runners_namespace     = "arc-runners"
   runner_scale_set_name = "panoptes-arc"
   kube_context          = "my-prod-cluster"
   ```

2. Export credentials:
   ```sh
   export TF_VAR_github_token=ghp_xxxx   # PAT path
   ```

3. Apply:
   ```sh
   make arc-ent-init
   make arc-ent-apply
   ```

---

## Using the runner in a workflow

```yaml
jobs:
  build:
    runs-on: panoptes-arc    # matches runner_scale_set_name
```

---

## Configuration reference

| Variable | Default | Description |
|---|---|---|
| `kubeconfig_path` | `~/.kube/config` | Path to kubeconfig |
| `kube_context` | `""` (current context) | kubectl context |
| `arc_version` | `0.9.3` | Helm chart version for both ARC charts |
| `arc_namespace` | `arc-systems` | ARC controller namespace |
| `runners_namespace` | `arc-runners` | Runner pods namespace |
| `runner_scale_set_name` | `panoptes-arc` | Value used in `runs-on` |
| `runner_image` | `ghcr.io/actions/runner:latest` | Runner container image |
| `container_mode` | `dind` | `dind`, `kubernetes`, or `""` |
| `min_runners` | `1` | Minimum idle runners |
| `max_runners` | `10` | Maximum concurrent runners |
| `github_config_url` | *(required)* | Repo or org URL |
| `auth_type` | `pat` | `pat` or `app` |
| `github_token` | *(required for pat)* | Supply via `TF_VAR_github_token` |
| `github_app_id` | *(required for app)* | GitHub App ID |
| `github_app_installation_id` | *(required for app)* | Installation ID |
| `github_app_private_key` | *(required for app)* | PEM key via `TF_VAR_github_app_private_key` |

---

## Teardown

```sh
make arc-ent-destroy
```

This removes the ARC Helm releases only. The Kubernetes cluster itself is
unaffected.
