# Local mode — ARC deployment guide

This guide covers deploying ARC onto the local kind cluster managed by
`infrastructure/clusters/local/` using `MODE=local` (the default).

See `INSTRUCTIONS.md` (one level up) for an overview of how local and enterprise
modes relate.

---

## Prerequisites

| Tool | Minimum |
|---|---|
| Terraform | ≥ 1.7.0 |
| kubectl | ≥ 1.28 |
| helm | ≥ 3.12 |
| kind | ≥ 0.24 |
| docker | ≥ 20.10 |
| curl, jq | any (chart download) |
| go | ≥ 1.21 | optional — only needed for the controller image source-build fallback |

The kind cluster must be running before deploying ARC:

```sh
make apply   # from the repo root — creates the kind cluster
```

---

## 1 — Set credentials

```sh
# Copy the secrets template
cp infrastructure/runners/arc/local/secrets.tfvars.example \
   infrastructure/runners/arc/local/secrets.tfvars

# Edit and fill in your GitHub PAT
$EDITOR infrastructure/runners/arc/local/secrets.tfvars
# Set: github_token = "ghp_..."
# Required PAT scopes:
#   repo-level runners → repo
#   org-level runners  → manage_runners:org
```

The `github_token` is used for:
- Chart download from ghcr.io (Method 1; Method 2 works without auth)
- Runner registration with GitHub

---

## 2 — Review `local.tfvars`

`local.tfvars` is committed and has safe defaults. Key fields to review:

| Field | Default | Notes |
|---|---|---|
| `github_config_url` | `https://github.com/vega-star/panoptes` | Change to your org/repo |
| `arc_namespace` | `action-runner-controller` | Namespace for the controller |
| `runner_pools` | `arc-runner-set` | Adjust `runner_scale_set_name` as needed |

---

## 3 — Deploy

### One-shot (recommended)

```sh
make arc-local-setup
```

This runs, in order: chart download → controller image pre-load → `terraform apply`.

### Step-by-step

```sh
make arc-local-pull-charts      # download .tgz (cached on disk)
make arc-local-load-images      # inject controller image into kind
make arc-local-apply            # terraform apply
```

---

## 4 — Verify

```sh
make arc-local-validate         # GitHub auth, controller logs, listener health
make arc-local-status           # Helm releases + controller pods
make arc-local-runners          # runner pods (appear only when jobs are queued)
make arc-local-logs             # tail controller logs
make arc-local-output           # Terraform outputs (includes runs-on labels)
```

To use the `runs-on` label in a workflow:

```yaml
jobs:
  build:
    runs-on: panoptes-arc-local   # value from arc-local-output → runner_pools[*].runner_scale_set_name
```

---

## Controller image pre-loading

Before `terraform apply`, the ARC controller image must be present in kind's
containerd. `arc-load-images` tries three methods:

| # | Method | Auth required |
|---|---|---|
| 1 | `docker pull` + `docker save \| ctr import` | none (public image) |
| 2 | OCI HTTP API (`scripts/load-oci-image.sh`) | optional PAT |
| 3 | Build from source (`scripts/build-controller.sh`) | none (requires `go`) |

Method 3 is the last resort and takes several minutes. It is triggered
automatically if methods 1 and 2 both fail.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `kind cluster not running` | `make apply` not run | `make apply` from repo root |
| `ImagePullBackOff` on controller pod | Image not pre-loaded | `make arc-local-load-images` |
| `401 Bad credentials` | Invalid or missing token | Update `local/secrets.tfvars`, re-run `make arc-local-apply` |
| `404` on registration token URL | Wrong `github_config_url` in `local.tfvars` | Update URL, re-apply |
| Listener pod not starting | Auth failure after controller is up | Check `make arc-local-validate` |

### Teardown

```sh
make arc-local-destroy    # remove Helm releases (keeps kind cluster)
make cluster-delete       # delete the kind cluster entirely
```
