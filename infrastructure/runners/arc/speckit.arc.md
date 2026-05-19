# Speckit: infrastructure/runners/arc — Actions Runner Controller

This directory contains Terraform + Helm automation for deploying [ARC v2 (scale sets)](https://github.com/actions/actions-runner-controller) — the Kubernetes-native GitHub Actions runner pool. It is split into two symmetric sub-modules, one per environment tier.

---

## Architecture position

```
infrastructure/
├── clusters/
│   └── local/          ← kind cluster (prerequisite for arc/local)
├── runners/
│   ├── arc/            ← this directory
│   │   ├── local/      ← ARC on the local kind cluster (testing)
│   │   └── enterprise/ ← ARC on any Kubernetes cluster (production)
│   └── self-host/      ← static Docker runner (no Kubernetes, manual token)
```

ARC and `self-host` are parallel runner strategies. You can mix them: run `self-host` for local Act simulations, use `arc/local` when you need to test real GitHub Actions dispatches locally, and promote to `arc/enterprise` in production.

---

## Sub-modules

| Directory | Target | Auth | Makefile prefix |
|---|---|---|---|
| `local/` | Local kind cluster | PAT (`TF_VAR_github_token`) | `arc-local-` |
| `enterprise/` | Any kubeconfig context | PAT **or** GitHub App | `arc-` |

Both modules share the same Terraform structure and variable names. The only differences are defaults (kubeconfig path, namespace, min/max runners) and the additional GitHub App auth path in `enterprise/`.

---

## How it works

```
Make target (arc-local-apply)
  │
  ├─▶ arc-local-check-cluster  verify kind cluster is up and reachable
  ├─▶ arc-local-pull-charts    download .tgz via OCI HTTP API + browser UA
  │     (skipped if .tgz already exists on disk — Make file-target semantics)
  │
  └─▶ terraform apply
        helm_release "arc_controller"   → gha-runner-scale-set-controller
        helm_release "arc_runner_set"   → gha-runner-scale-set
```

Charts are downloaded once by Make (via `curl`, not `helm pull`) and stored as `.tgz` files in `charts/`. Terraform reads these local files — it never contacts `ghcr.io` directly.

### Container image pre-loading (`arc-local-load-images`)

Before `terraform apply`, the ARC controller image must be present in the kind cluster. The kind node's containerd cannot pull from `ghcr.io` when the `pkg-containers.githubusercontent.com` CDN resets connections (the same network-level block that affects chart downloads). `arc-local-load-images` tries three methods in order:

| # | Method | Auth required | When used |
|---|---|---|---|
| 1 | **`docker pull` + `kind load docker-image`** | none (public image) | Default; works when the host Docker daemon can reach ghcr.io CDN |
| 2 | **OCI HTTP API** (`scripts/load-oci-image.sh`) | optional PAT | Fallback 1: bearer-token exchange → manifest digest → CDN capture → browser UA |
| 3 | **Build from source** (`scripts/build-controller.sh`) | none | Fallback 2: downloads GitHub source tarball, compiles with Go, builds a Docker image using `gcr.io/distroless/static:nonroot` |

Method 3 requires `go ≥ 1.21` on the host but avoids `ghcr.io` and its CDN entirely.

`arc-local-apply` depends on `arc-local-load-images`, so this runs automatically on every apply. Re-running after the image is already in the cluster is instant (kind detects the image is present).

### Chart download: two-method strategy

Charts are only distributed as OCI artifacts on ghcr.io — no direct `.tgz` downloads exist on GitHub Releases. `arc-local-pull-charts` / `arc-pull-charts` try both methods in order:

| # | Method | Auth required | Notes |
|---|---|---|---|
| 1 | **OCI HTTP API** (`curl`) | GitHub PAT | Token exchange → manifest digest → CDN redirect → browser UA download. 5 retries with 4s backoff. |
| 2 | **Source tarball** (`curl` + `tar`) | None | Downloads the public `archive/refs/tags/gha-runner-scale-set-<ver>.tar.gz`, extracts the `charts/` directories, repacks each as a `.tgz` with plain `tar -czf`. |

Method 2 completely bypasses ghcr.io and its CDN. It only runs if Method 1 fails for any chart. Both charts are cached on disk — once the `.tgz` files exist the download step is skipped.

#### Why `curl` instead of `helm pull` for Method 1

`helm pull oci://ghcr.io/...` triggers a redirect to `pkg-containers.githubusercontent.com` (the GitHub CDN). In some network environments the CDN resets the TCP connection mid-transfer for non-browser agents. The OCI HTTP API approach works around this: capture the CDN redirect URL via `--max-redirs 0 -w '%{redirect_url}'`, then download that URL with `--http1.1` and a browser `User-Agent`. If there's no redirect (blob served directly from ghcr.io), fall back to direct download.

---

## Prerequisites

### Common

| Tool | Minimum version |
|---|---|
| Terraform | ≥ 1.7.0 |
| curl | any (ships with every distro) |
| jq | any |
| tar | any POSIX-compatible |
| kubectl | ≥ 1.28 |

### `local/` only

- The kind cluster must be running: `make apply` from the repo root.
- kubeconfig is at `infrastructure/clusters/local/.kube/config` (created automatically by `make apply`).
- **`go ≥ 1.21`** — used as a last-resort fallback for building the controller image when the ghcr.io CDN is unreachable. Not required if `docker pull` or the OCI download script succeeds.

### `enterprise/` only

- A Kubernetes cluster reachable via your current kubeconfig context (or the context specified in `.tfvars`).
- See `enterprise/INSTRUCTIONS.md` for full cloud setup details.

---

## Authentication

### Chart downloads

| Module | Variable | Scope |
|---|---|---|
| `local/` | `TF_VAR_github_token` | reuses the runner-registration PAT |
| `enterprise/` | `TF_VAR_ghcr_token` | dedicated PAT, `read:packages` is sufficient |

### Runner registration

| Scope | auth_type | Required credential | PAT scope |
|---|---|---|---|
| Repository | `pat` | `TF_VAR_github_token` | `repo` |
| Organisation | `pat` | `TF_VAR_github_token` | `manage_runners:org` |
| Organisation (recommended) | `app` | `TF_VAR_github_app_id`, `TF_VAR_github_app_installation_id`, `TF_VAR_github_app_private_key` | Actions R/W |

GitHub App auth (`auth_type = "app"`) is only available in `enterprise/`.

---

## Quick start — local

```sh
# 1. Cluster must be running
make apply

# 2. Export PAT
export TF_VAR_github_token=ghp_xxxxxxxxxxxxxxxxxxxx

# 3. Optionally verify cluster state first
make arc-local-check-cluster

# 4. Deploy ARC
make arc-local-apply

# 5. Verify
make arc-local-status
make arc-local-runners
```

Expected output after apply:

```
NAMESPACE     NAME             STATUS
arc-systems   arc              deployed
arc-runners   arc-runner-set   deployed
```

---

## Quick start — enterprise

```sh
# 1. Point kubectl at your cluster
kubectl config use-context my-cluster

# 2. Create a .tfvars (never commit secrets)
cat > infrastructure/runners/arc/enterprise/.tfvars <<'EOF'
github_config_url     = "https://github.com/vega-star"
arc_version           = "0.9.3"
runner_scale_set_name = "panoptes-arc"
kube_context          = "my-cluster"
EOF

# 3. Export credentials
export TF_VAR_ghcr_token=ghp_xxxx   # chart download
export TF_VAR_github_token=ghp_xxxx # if auth_type = pat

# 4. Deploy
make arc-apply

# 5. Verify
kubectl get pods -n arc-runners
```

---

## Using ARC runners in workflows

Set `runs-on` to the `runner_scale_set_name` variable value:

```yaml
# local/ default: panoptes-arc-local
jobs:
  build:
    runs-on: panoptes-arc-local

# enterprise/ default: panoptes-arc
jobs:
  deploy:
    runs-on: panoptes-arc
```

> **Act compatibility:** Act does not emulate ARC. The `arc-local-*` and `arc-*`
> runners are only used when workflows are triggered through real GitHub Actions
> (GitHub.com UI, `gh workflow run`, or push events picked up by the registered
> runner). Use `make dotnet` / `make java` / etc. for local Act runs.

---

## Makefile targets

### `arc-local-*` (local kind cluster)

| Target | Description |
|---|---|
| `make arc-local-check-cluster` | Verify kind cluster exists, kubeconfig is present, nodes are reachable |
| `make arc-local-pull-charts` | Download chart tarballs (automatic dependency of apply/plan) |
| `make arc-local-init` | `terraform init` |
| `make arc-local-plan` | Download charts + `terraform plan` |
| `make arc-local-apply` | Download charts + cluster check + `terraform apply` |
| `make arc-local-destroy` | `terraform destroy` |
| `make arc-local-output` | Show Terraform outputs, including the `runs-on` label |
| `make arc-local-status` | List Helm releases in both ARC namespaces |
| `make arc-local-runners` | Show runner pods in `arc-runners` namespace |
| `make arc-local-logs` | Tail ARC controller logs |

### `arc-*` (enterprise — any cluster)

| Target | Description |
|---|---|
| `make arc-pull-charts` | Download chart tarballs |
| `make arc-init` | `terraform init` |
| `make arc-plan` | Download charts + `terraform plan` |
| `make arc-apply` | Download charts + `terraform apply` |
| `make arc-destroy` | `terraform destroy` |
| `make arc-output` | Show Terraform outputs |

---

## Configuration reference

### `local/` variables

| Variable | Default | Description |
|---|---|---|
| `cluster_name` | `panoptes-local` | kind cluster name |
| `kubeconfig_path` | `../../../clusters/local/.kube/config` | kubeconfig written by `make apply` |
| `arc_version` | `0.9.3` | Helm chart version for both ARC charts |
| `arc_namespace` | `arc-systems` | Namespace for the ARC controller |
| `runners_namespace` | `arc-runners` | Namespace where runner pods are created |
| `runner_scale_set_name` | `panoptes-arc-local` | Value used in `runs-on` |
| `runner_image` | `ghcr.io/actions/runner:latest` | Runner container image |
| `container_mode` | `dind` | `dind` (works in kind), `kubernetes`, or `""` |
| `min_runners` | `0` | Minimum idle runners |
| `max_runners` | `5` | Maximum concurrent runners |
| `github_config_url` | `https://github.com/vega-star/panoptes` | Repo or org URL |
| `github_token` | *(required, no default)* | Supply via `TF_VAR_github_token` |

### `enterprise/` variables

Same as above plus:

| Variable | Default | Description |
|---|---|---|
| `kube_context` | `""` (current context) | kubectl context |
| `auth_type` | `pat` | `pat` or `app` |
| `github_app_id` | `""` | GitHub App ID (app auth only) |
| `github_app_installation_id` | `""` | Installation ID (app auth only) |
| `github_app_private_key` | `""` | PEM key via `TF_VAR_github_app_private_key` |
| `min_runners` | `1` | Higher default for production |
| `max_runners` | `10` | Higher default for production |

---

## Swapping the runner image

The default image (`ghcr.io/actions/runner:latest`) is a minimal runner with no CI tooling. To use the Panoptes general runner (JDK, .NET, Python, Maven, Docker CLI, Snyk, SonarScanner, Helm, etc.):

```sh
# Build the Panoptes runner image
make runner-build   # produces panoptes/self-hosted-runner:1.0

# Load into the local kind cluster
kind load docker-image panoptes/self-hosted-runner:1.0 --name panoptes-local
```

Then set in `.tfvars`:

```hcl
runner_image = "panoptes/self-hosted-runner:1.0"
```

For `enterprise/`, push the image to a registry the cluster can pull from before setting this value.

---

## Adding a second runner pool

Add a second `helm_release "arc_runner_set_<name>"` block to `main.tf` with a distinct `name`, `namespace`, and `runner_scale_set_name`. This gives you separate pools (e.g. one for builds, one for deployments) selectable via `runs-on`.

```hcl
resource "helm_release" "arc_runner_set_deploy" {
  name      = "arc-runner-set-deploy"
  namespace = "arc-runners-deploy"
  chart     = local.runner_chart
  # ...
  values = [yamlencode({
    runnerScaleSetName = "panoptes-arc-deploy"
    maxRunners         = 2
    # ...
  })]
}
```

---

## Teardown

```sh
# Local
make arc-local-destroy

# Enterprise
make arc-destroy
```

Both commands remove only the ARC Helm releases. The cluster itself is unaffected. To also remove the kind cluster: `make cluster-delete`.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `connection reset by peer` during chart download | ghcr.io CDN is flaky | Method 1 retries automatically (5×). If all retries fail, Method 2 (source tarball, no auth) runs automatically. |
| `chart not found` error in Terraform | `arc-local-pull-charts` / `arc-pull-charts` was skipped | Delete the stale `.tgz` from `charts/` and re-run `make arc-local-apply` / `make arc-apply` |
| Runner pods stuck in `Pending` | No node capacity or image pull failure | `kubectl describe pod -n arc-runners <pod>` |
| `failed to acquire listener` in runner logs | Token expired or already consumed | Generate a fresh PAT and re-run `arc-apply` |
| Runners visible in GitHub but never pick up jobs | `runs-on` label mismatch | Confirm `runner_scale_set_name` matches the `runs-on` value in the workflow |
