# Speckit: infrastructure/runners/arc — Actions Runner Controller

This directory deploys [ARC v2 (scale sets)](https://github.com/actions/actions-runner-controller) — the Kubernetes-native GitHub Actions runner pool. A single Terraform module and one Makefile cover both local (kind) and enterprise (any cluster) deployments. Switch between them with `MODE=local` (default) or `MODE=enterprise`.

---

## Architecture position

```
infrastructure/
├── clusters/
│   └── local/          ← kind cluster (prerequisite for MODE=local)
├── runners/
│   ├── arc/            ← this directory
│   │   ├── module/     ← shared Terraform module (controller + runner sets)
│   │   ├── main.tf     ← root: provider config + module call
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   ├── versions.tf
│   │   ├── local.tfvars           ← local mode defaults (committed)
│   │   ├── enterprise.tfvars.example  ← enterprise template (copy → enterprise.tfvars)
│   │   ├── secrets.tfvars.example ← secrets template (copy → secrets.tfvars, gitignored)
│   │   ├── arc.mk                 ← unified Makefile (MODE=local|enterprise)
│   │   └── scripts/               ← local-only helper scripts
│   └── self-host/      ← static Docker runner (no Kubernetes, manual token)
```

ARC and `self-host` are parallel runner strategies. You can mix them: run `self-host` for local Act simulations, use `MODE=local` when you need to test real GitHub Actions dispatches locally, and promote to `MODE=enterprise` in production.

---

## Modes

| | `MODE=local` (default) | `MODE=enterprise` |
|---|---|---|
| Target cluster | Local kind cluster | Any kubeconfig context |
| tfvars file | `local.tfvars` (committed) | `enterprise.tfvars` (copy from example) |
| Auth | PAT only | PAT **or** GitHub App |
| Controller image | Pre-loaded via `arc-load-images` | Pulled by in-cluster containerd |
| Controller timeout | 600 s | 300 s |
| Min/max runners | 0 / 5 | 1 / 10 (adjust in tfvars) |

The only difference from a user's perspective is the `MODE=` flag (or none for local) and the tfvars file.

---

## How it works

```
make arc-apply [MODE=local]
  │
  ├─▶ arc-check-cluster   verify kind cluster is up (local only)
  ├─▶ arc-pull-charts     download .tgz via OCI HTTP API + browser UA
  │     (skipped if .tgz already exists on disk — Make file-target semantics)
  ├─▶ arc-load-images     pre-load controller image into kind (local only)
  │
  └─▶ terraform apply
        module "arc"
          helm_release "arc_controller"   → gha-runner-scale-set-controller
          helm_release "arc_runner_set"   → gha-runner-scale-set (one per pool)
```

Charts are downloaded once by Make (via `curl`, not `helm pull`) and stored as `.tgz` files in `charts/`. Terraform reads these local files — it never contacts `ghcr.io` directly.

### Container image pre-loading (`arc-load-images`, local only)

Before `terraform apply`, the ARC controller image must be present in the kind cluster's containerd. `arc-load-images` tries three methods in order:

| # | Method | Auth required | When used |
|---|---|---|---|
| 1 | **`docker pull` + `kind load docker-image`** | none (public image) | Default |
| 2 | **OCI HTTP API** (`scripts/load-oci-image.sh`) | optional PAT | Fallback: CDN workaround |
| 3 | **Build from source** (`scripts/build-controller.sh`) | none | Fallback: compiles from GitHub tarball |

Method 3 requires `go ≥ 1.21` on the host.

### Chart download: two-method strategy

| # | Method | Auth required | Notes |
|---|---|---|---|
| 1 | **OCI HTTP API** (`curl`) | GitHub PAT | Bearer-token exchange → CDN redirect capture → browser UA download |
| 2 | **Source tarball** | None | Downloads `archive/refs/tags/…tar.gz`, repacks as `.tgz`. Bypasses ghcr.io entirely. |

---

## Prerequisites

| Tool | Minimum | Notes |
|---|---|---|
| Terraform | ≥ 1.7.0 | |
| kubectl | ≥ 1.28 | |
| helm | ≥ 3.12 | for status/debug commands |
| curl, jq, tar | any | chart download |
| kind | ≥ 0.24 | local mode only |
| docker | ≥ 20.10 | local mode only |
| go | ≥ 1.21 | local mode only; CDN fallback for controller image |

For local mode, the kind cluster must be running: `make apply` from the repo root.

---

## Quick start — local

```sh
# 1. Cluster must be running
make apply

# 2. Copy secrets template and fill in your GitHub PAT
cp infrastructure/runners/arc/secrets.tfvars.example \
   infrastructure/runners/arc/secrets.tfvars
# Edit: github_token = "ghp_..."

# 3. Full bootstrap (charts + images + apply)
make arc-local-setup

# 4. Verify
make arc-local-status
make arc-local-runners
```

---

## Quick start — enterprise

```sh
# 1. Copy and fill in the enterprise tfvars
cd infrastructure/runners/arc
cp enterprise.tfvars.example enterprise.tfvars
$EDITOR enterprise.tfvars   # set github_config_url, kube_context, runner_pools

# 2. Export credentials
export TF_VAR_github_token=ghp_xxxx   # if auth_type = pat
# or set github_app_* vars if auth_type = app

# 3. Deploy
make arc-apply MODE=enterprise

# 4. Verify
make arc-output MODE=enterprise
kubectl get pods -n arc-runners
```

---

## Makefile targets

All targets accept `MODE=local` (default) or `MODE=enterprise`.

The `arc-local-*` root Makefile aliases map to `arc-*` with `MODE=local`, so existing muscle memory still works.

| Root target | Sub-Makefile call | Description |
|---|---|---|
| `make arc-local-setup` | `arc-setup MODE=local` | Full bootstrap: charts + images + apply |
| `make arc-local-pull-charts` | `arc-pull-charts MODE=local` | Download chart tarballs |
| `make arc-local-check-cluster` | `arc-check-cluster MODE=local` | Verify kind cluster is reachable |
| `make arc-local-load-images` | `arc-load-images MODE=local` | Pre-load controller image into kind |
| `make arc-local-init` | `arc-init MODE=local` | `terraform init` |
| `make arc-local-plan` | `arc-plan MODE=local` | `terraform plan` |
| `make arc-local-apply` | `arc-apply MODE=local` | `terraform apply` |
| `make arc-local-destroy` | `arc-destroy MODE=local` | `terraform destroy` |
| `make arc-local-output` | `arc-output MODE=local` | Show outputs (incl. `runs-on` label) |
| `make arc-local-status` | `arc-status MODE=local` | Helm release status + pod summary |
| `make arc-local-runners` | `arc-runners MODE=local` | Show runner pods |
| `make arc-local-logs` | `arc-logs MODE=local` | Tail controller logs |
| `make arc-local-events` | `arc-events MODE=local` | Kubelet events (ImagePullBackOff) |
| `make arc-local-debug` | `arc-debug MODE=local` | Full snapshot: releases + pods + events |
| `make arc-apply MODE=enterprise` | `arc-apply MODE=enterprise` | Deploy to any cluster |
| `make arc-destroy MODE=enterprise` | `arc-destroy MODE=enterprise` | Remove from any cluster |

---

## Authentication

### Chart downloads

A single `GITHUB_TOKEN` (or `TF_VAR_github_token`) is used for both modes. Token resolution order:
1. `GITHUB_TOKEN` env var
2. `TF_VAR_github_token` env var
3. `github_token` field in `secrets.tfvars`

### Runner registration

| auth_type | Required credentials | PAT scopes |
|---|---|---|
| `pat` (default) | `TF_VAR_github_token` | `repo` (repo runners) or `manage_runners:org` (org runners) |
| `app` | `TF_VAR_github_app_id`, `TF_VAR_github_app_installation_id`, `TF_VAR_github_app_private_key` | Actions R/W (via App) |

---

## Configuration reference

### Root variables (`variables.tf`)

| Variable | Default | Description |
|---|---|---|
| `kubeconfig_path` | `~/.kube/config` | Path to kubeconfig; overridden in `local.tfvars` |
| `kube_context` | `""` (current context) | kubectl context |
| `arc_version` | `0.9.3` | Helm chart version for both charts |
| `arc_namespace` | `arc-systems` | Namespace for the ARC controller |
| `controller_timeout` | `300` | Helm timeout (s); `local.tfvars` sets `600` |
| `runner_timeout` | `300` | Helm timeout per runner scale set |
| `runner_pools` | single pool `panoptes-arc` | Map of runner scale sets to deploy |
| `github_config_url` | *(required)* | GitHub repo or org URL |
| `auth_type` | `pat` | `pat` or `app` |
| `github_token` | `""` (via env) | PAT — supply via `TF_VAR_github_token` |
| `github_app_id` | `""` | App ID (app auth only) |
| `github_app_installation_id` | `""` | Installation ID (app auth only) |
| `github_app_private_key` | `""` (via env) | PEM key (app auth only) |

### `runner_pools` object attributes

| Attribute | Default | Description |
|---|---|---|
| `namespace` | `arc-runners` | Kubernetes namespace for this pool's pods |
| `runner_scale_set_name` | *(required)* | Label used in `runs-on` in workflows |
| `github_config_url` | `""` (inherits root) | Override per-pool if needed |
| `runner_image` | `ghcr.io/actions/runner:latest` | Runner container image |
| `container_mode` | `dind` | `dind`, `kubernetes`, or `""` |
| `min_runners` | `1` | Minimum idle runners |
| `max_runners` | `10` | Maximum concurrent runners |

---

## Adding a second runner pool

Add an entry to `runner_pools` in the relevant `.tfvars`:

```hcl
runner_pools = {
  "arc-runner-set" = {
    runner_scale_set_name = "panoptes-arc-local"
    min_runners           = 0
    max_runners           = 5
  }
  "arc-runner-builds" = {
    runner_scale_set_name = "panoptes-arc-builds"
    runner_image          = "panoptes/self-hosted-runner:1.0"
    min_runners           = 0
    max_runners           = 3
  }
}
```

Each entry creates one independent Helm release and one GitHub-registered scale set.

---

## Using ARC runners in workflows

```yaml
# local default (runner_scale_set_name in local.tfvars):
jobs:
  build:
    runs-on: panoptes-arc-local

# enterprise default (runner_scale_set_name in enterprise.tfvars):
jobs:
  deploy:
    runs-on: panoptes-arc
```

Run `make arc-local-output` (or `make arc-output MODE=enterprise`) to see the exact label for each pool.

---

## Swapping the runner image

The default image (`ghcr.io/actions/runner:latest`) is a minimal runner. To use the Panoptes general runner:

```sh
make runner-build   # produces panoptes/self-hosted-runner:1.0
kind load docker-image panoptes/self-hosted-runner:1.0 --name panoptes-local
```

Then set `runner_image = "panoptes/self-hosted-runner:1.0"` in the relevant `.tfvars`. For enterprise, push the image to a registry the cluster can pull from first.

---

## Teardown

```sh
make arc-local-destroy               # local
make arc-destroy MODE=enterprise     # enterprise
```

Both commands remove only the ARC Helm releases. The cluster is unaffected. To also remove the kind cluster: `make cluster-delete`.

---

## Migration note (from dual-directory to module layout)

The previous structure had separate `local/` and `enterprise/` Terraform root modules with duplicated resources. These were replaced by:
- A single `module/` containing the shared `helm_release` resources
- A single root (`main.tf`) with provider config and module call
- `MODE=` in `arc.mk` selecting `local.tfvars` vs `enterprise.tfvars`

**Existing deployments:** the old `local/terraform.tfstate` and `enterprise/terraform.tfstate` are no longer valid (resource addresses changed from `helm_release.*` to `module.arc.helm_release.*`). Run `arc-destroy` against the old config first, or use `terraform state mv` to migrate.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `connection reset by peer` during chart download | ghcr.io CDN is flaky | Method 1 retries automatically (5×). Method 2 (source tarball, no auth) runs if all retries fail. |
| `chart not found` error in Terraform | Chart `.tgz` is stale or missing | Delete `charts/*.tgz` and re-run the apply target |
| Runner pods stuck in `Pending` | No node capacity or image pull failure | `kubectl describe pod -n arc-runners <pod>` |
| Pod in `ImagePullBackOff` | Controller image not in kind | `make arc-local-load-images` (builds from source if CDN is blocked) |
| `failed to acquire listener` in runner logs | Token expired or already consumed | Generate a fresh PAT and re-run `arc-apply` |
| Runners visible in GitHub but never pick up jobs | `runs-on` label mismatch | Confirm `runner_scale_set_name` matches the `runs-on` value in the workflow |

> **Act compatibility:** Act does not emulate ARC. ARC runners only receive jobs dispatched through `github.com`. Use `make dotnet` / `make java` / etc. for local Act runs.
