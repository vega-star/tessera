# Local ARC — Actions Runner Controller on kind

This directory deploys the [ARC v2 (scale sets)](https://github.com/actions/actions-runner-controller)
controller and one or more runner scale sets onto the **local kind cluster** managed by
`infrastructure/clusters/local`. Runners registered here are real GitHub-registered runners —
jobs dispatched from `github.com` land on your kind cluster.

---

## How it fits in the architecture

```
infrastructure/
├── clusters/
│   └── local/      ← kind cluster (Terraform + null_resource)
├── runners/
│   ├── arc/
│   │   ├── local/       ← ARC controller + runner pools on the local cluster  ◀ here
│   │   └── enterprise/  ← ARC on a real Kubernetes cluster
│   └── self-host/       ← static Docker self-hosted runner (manual token)
```

| Concern | `arc/local` | `arc/enterprise` |
|---|---|---|
| Target cluster | kind (local) | Any kubeconfig context |
| Auth | PAT only (`TF_VAR_github_token`) | PAT **or** GitHub App |
| Container mode | `dind` (works in kind) | `dind` / `kubernetes` |
| Controller image | pre-loaded via `arc-local-load-images` | pulled by in-cluster containerd |
| Makefile entry | `make arc-local-*` | `make arc-*` |

> **Act vs ARC:** Act runs jobs locally in Docker containers — it bypasses GitHub's
> dispatch mechanism entirely. ARC runners only receive jobs dispatched through
> `github.com` (push/PR triggers, `workflow_dispatch`, `gh workflow run`). The two
> systems are parallel and do not interact.

---

## Prerequisites

| Tool | Purpose |
|---|---|
| `terraform` ≥ 1.7 | Helm releases |
| `helm` | Status / debug commands |
| `kubectl` | Status / log commands |
| `kind` | Cluster check + image loading |
| `docker` | Image pre-loading |
| `curl`, `jq` | Chart download |
| `go` ≥ 1.21 | Controller image build (CDN fallback) |

The kind cluster must already be running:
```sh
make apply    # from the repo root — creates the cluster and writes the kubeconfig
```

---

## Quick start

```sh
# 1. Create secrets.tfvars from the template (gitignored automatically)
cp secrets.tfvars.example secrets.tfvars
$EDITOR secrets.tfvars   # fill in github_token

# 2. Run the full bootstrap (from the repo root)
make arc-local-setup
```

`arc-local-setup` does everything in order: validates prerequisites → creates
`secrets.tfvars` interactively if missing → pulls charts → pre-loads the controller
image into kind → `terraform init` → `terraform apply`.

Or step-by-step:
```sh
make arc-local-pull-charts
make arc-local-load-images
make arc-local-init
make arc-local-apply
```

---

## Secrets file (`secrets.tfvars`)

Keep tokens out of `.tfvars` (which may be committed). Put them in `secrets.tfvars` —
it is always gitignored via `**/secrets*` in the root `.gitignore`.

```hcl
# secrets.tfvars
github_token = "ghp_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
```

Both Make targets and the setup script pick this file up automatically via:
```makefile
SECRETS_FLAG = $(if $(wildcard secrets.tfvars),-var-file=secrets.tfvars,)
```

---

## Verifying GitHub registration

After a successful apply, verify the runners appear in GitHub:

1. **GitHub UI:** go to  
   `https://github.com/vega-star/panoptes` → **Settings → Actions → Runners**  
   You should see one entry per `runner_scale_set_name` defined in `runner_pools`.  
   The status will be **Idle** when `min_runners > 0`, or **No runners** (but scale
   set is registered) when `min_runners = 0` — this is normal for on-demand scaling.

2. **In-cluster health check:**
   ```sh
   make arc-local-status    # Helm releases — both should be 'deployed'
   make arc-local-runners   # pods in arc-runners namespace
   make arc-local-logs      # controller logs — look for "Registered runner scale set"
   ```

3. **Controller log confirms registration:**
   ```
   msg="Registered runner scale set"  name=panoptes-arc-local
   ```

### Why runners don't appear (common causes)

| Symptom | Cause | Fix |
|---|---|---|
| Controller pod `ImagePullBackOff` | kind can't reach `pkg-containers.githubusercontent.com` | `make arc-local-load-images` (builds from source) |
| Controller pod running but no runners in GitHub UI | Wrong `github_config_url` or token lacks scope | Check `.tfvars` URL and PAT scope |
| `arc` Helm release is `failed` | Image was never pre-loaded | `make arc-local-destroy && make arc-local-apply` |
| Runners show **Offline** | Pod started but can't reach `api.github.com` | Check outbound HTTPS from kind node |

> **Note on the CDN block:** `pkg-containers.githubusercontent.com:443` resets TLS
> connections from this host. This affects Docker, containerd inside kind, and curl.
> The solution is to pre-build the controller image from source using
> `scripts/build-controller.sh` and load it into kind with `kind load docker-image`.
> `make arc-local-load-images` does this automatically as a fallback (Method 3).

---

## Runner pools

Each entry in `runner_pools` becomes one independent Helm release (one ARC scale set).
All pools share one controller but are registered as separate runner groups on GitHub.

### Current pool (`.tfvars`)

```hcl
runner_pools = {
  "arc-runner-set" = {
    namespace             = "arc-runners"
    runner_scale_set_name = "panoptes-arc-local"   # use this in runs-on
    runner_image          = "ghcr.io/actions/runner:latest"
    container_mode        = "dind"
    min_runners           = 0
    max_runners           = 5
  }
}
```

### Adding a new pool without disrupting existing runners

Terraform manages each pool as `helm_release["<key>"]`. Adding a new key only creates
new resources — existing releases are never modified or restarted.

**Step 1:** Add an entry to `runner_pools` in `.tfvars`:

```hcl
runner_pools = {
  # existing pool — untouched
  "arc-runner-set" = {
    namespace             = "arc-runners"
    runner_scale_set_name = "panoptes-arc-local"
    runner_image          = "ghcr.io/actions/runner:latest"
    container_mode        = "dind"
    min_runners           = 0
    max_runners           = 5
  }

  # new pool — created by this apply, nothing else changes
  "arc-runner-builds" = {
    namespace             = "arc-runners-builds"
    runner_scale_set_name = "panoptes-arc-builds"
    runner_image          = "panoptes/general-runner:1.0"   # custom toolchain image
    container_mode        = "dind"
    min_runners           = 0
    max_runners           = 3
  }
}
```

**Step 2:** If the new pool uses a custom image, pre-load it into kind:
```sh
kind load docker-image panoptes/general-runner:1.0 --name panoptes-local
```

**Step 3:** Apply — only the new release is created:
```sh
make arc-local-apply
```

**Step 4:** Use the new label in a workflow:
```yaml
jobs:
  build:
    runs-on: panoptes-arc-builds
```

### Removing a pool

Delete the key from `runner_pools` in `.tfvars` and run `make arc-local-apply`.
Terraform will destroy only the removed pool's Helm release.

---

## Configuration reference

### `.tfvars` (non-secret config)

| Variable | Default | Description |
|---|---|---|
| `cluster_name` | `panoptes-local` | kind cluster name |
| `kubeconfig_path` | `../../../clusters/local/.kube/config` | written by `make apply` |
| `arc_version` | `0.9.3` | Helm chart version for both ARC charts |
| `arc_namespace` | `arc-systems` | Namespace for the ARC controller |
| `github_config_url` | *(required)* | Repo or org URL — where runners register |
| `runner_pools` | single default pool | Map of scale sets; see section above |

### `secrets.tfvars` (tokens — always gitignored)

| Variable | Required | Description |
|---|---|---|
| `github_token` | yes | PAT — `repo` scope for repo runners, `manage_runners:org` for org runners |

---

## Makefile targets

| Target | Description |
|---|---|
| `arc-local-setup` | Full bootstrap: check → secrets → charts → image → apply |
| `arc-local-pull-charts` | Download Helm chart tarballs (OCI → source tarball) |
| `arc-local-load-images` | Pre-load controller image into kind (3-method fallback) |
| `arc-local-check-cluster` | Verify kind cluster is reachable |
| `arc-local-init` | `terraform init` |
| `arc-local-plan` | Plan without applying |
| `arc-local-apply` | Deploy / update ARC |
| `arc-local-destroy` | Remove all ARC Helm releases |
| `arc-local-output` | Show runner pool labels and namespaces |
| `arc-local-status` | List ARC Helm releases on the cluster |
| `arc-local-runners` | Show runner pods |
| `arc-local-logs` | Tail ARC controller logs |

---

## Teardown

```sh
make arc-local-destroy
```

Removes only the ARC Helm releases. The kind cluster is unaffected.
To also remove the cluster: `make cluster-delete`.
