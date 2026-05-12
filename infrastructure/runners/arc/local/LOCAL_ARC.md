# Local ARC — Actions Runner Controller on kind

This directory deploys the [ARC v2 (scale sets)](https://github.com/actions/actions-runner-controller)
controller and a runner scale set onto the **local kind cluster** managed by
`infrastructure/clusters/local`. It mirrors the `runners/self-host/` approach for real GitHub
runners, but runs entirely inside your local Kubernetes cluster for testing.

---

## How it fits in the architecture

```
infrastructure/
├── clusters/
│   └── local/      ← kind cluster + Helm workload (Terraform, null_resource)
├── runners/
│   ├── arc/
│   │   ├── local/       ← ARC controller + runner scale set on the local cluster  ◀ here
│   │   └── enterprise/  ← ARC on a real Kubernetes cluster
│   └── self-host/       ← static Docker self-hosted runner (manual token)
```

`local-arc` and `arc` are intentionally symmetric:

| Concern | `arc/local` | `arc/enterprise` |
|---|---|---|
| Target cluster | kind (local) | Any kubeconfig context |
| Auth | PAT via `TF_VAR_github_token` | PAT or GitHub App |
| Runner image | `ghcr.io/actions/runner:latest` | Configurable |
| Container mode | `dind` (works in kind) | `dind` / `kubernetes` |
| Makefile entry | `make arc-*` (delegates here) | `make arc-ent-*` |

---

## Prerequisites

1. The kind cluster must already be running:
   ```sh
   make apply            # from the repo root
   ```

2. The kubeconfig must exist at `infrastructure/clusters/local/.kube/config` (the
   `make apply` target creates it automatically).

3. Terraform and Helm must be installed locally.

4. A GitHub PAT with the correct scope:

   | Runner scope | Required PAT scope |
   |---|---|
   | Repository runner | `repo` |
   | Organisation runner | `manage_runners:org` |

---

## Quick start

```sh
# Export your PAT — never put it in a file
export TF_VAR_github_token=ghp_xxxxxxxxxxxxxxxxxxxx

# Deploy ARC from the repo root
make arc-init
make arc-apply
```

After `arc-apply` you should see two new Helm releases in the cluster:

```
NAMESPACE     NAME             CHART
arc-systems   arc              gha-runner-scale-set-controller
arc-runners   arc-runner-set   gha-runner-scale-set
```

Use `make arc-runners` to watch pods come up as jobs are dispatched.

---

## Using the local ARC runner in a workflow

Set `runs-on` to the scale-set name (default: `panoptes-arc-local`):

```yaml
jobs:
  build:
    runs-on: panoptes-arc-local
```

> **Act**: Act does not emulate ARC. Use the local ARC runners only when
> triggering workflows through actual GitHub Actions (e.g. via `workflow_dispatch`
> on GitHub.com or `gh workflow run`).

---

## Changing the runner image

The default image (`ghcr.io/actions/runner:latest`) provides a minimal runner.
To use the Panoptes toolchain image, first build it:

```sh
make runner-build      # builds panoptes/self-hosted-runner:1.0
```

Then either:
- Load it into kind: `kind load docker-image panoptes/self-hosted-runner:1.0 --name panoptes-local`
- Override in `.tfvars`:
  ```hcl
  runner_image = "panoptes/self-hosted-runner:1.0"
  ```

---

## Configuration reference (`.tfvars`)

| Variable | Default | Description |
|---|---|---|
| `cluster_name` | `panoptes-local` | kind cluster name |
| `kubeconfig_path` | `../../../clusters/local/.kube/config` | kubeconfig written by `make apply` |
| `arc_version` | `0.9.3` | Helm chart version for both ARC charts |
| `arc_namespace` | `arc-systems` | Namespace for the ARC controller |
| `runners_namespace` | `arc-runners` | Namespace where runner pods are created |
| `runner_scale_set_name` | `panoptes-arc-local` | Value used in `runs-on` |
| `runner_image` | `ghcr.io/actions/runner:latest` | Runner container image |
| `container_mode` | `dind` | `dind`, `kubernetes`, or `""` |
| `min_runners` | `0` | Minimum idle runners |
| `max_runners` | `5` | Maximum concurrent runners |
| `github_config_url` | `https://github.com/vega-star/panoptes` | Repo or org URL |
| `github_token` | *(required, no default)* | Supply via `TF_VAR_github_token` |

---

## Teardown

```sh
make arc-destroy
```

This removes only the ARC Helm releases. The kind cluster itself is unaffected.
To remove the cluster: `make cluster-delete`.
