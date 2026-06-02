# Enterprise mode — ARC deployment guide

This guide covers deploying ARC onto any Kubernetes cluster (cloud-managed,
on-premises, or another kind cluster) using `MODE=enterprise`.

See `INSTRUCTIONS.md` (one level up) for an overview of how local and enterprise
modes relate.

---

## Prerequisites

| Tool | Minimum |
|---|---|
| Terraform | ≥ 1.7.0 |
| kubectl | ≥ 1.28 |
| helm | ≥ 3.12 |
| curl, jq | any (chart download) |
| A valid kubeconfig | pointing at the target cluster |

The kind cluster and Docker are **not** required for enterprise mode. But the target cluster must be reachable and have sufficient permissions for ARC to create resources and register runners.

---

## 1 — Configure the tfvars

```sh
cd infrastructure/runners/arc
cp enterprise.tfvars.example enterprise.tfvars
$EDITOR enterprise.tfvars
```

Mandatory fields:

| Field | Example | Notes |
|---|---|---|
| `kubeconfig_path` | `"~/.kube/config"` | Must exist and be readable |
| `kube_context` | `"my-cluster"` | Leave `""` to use current context |
| `github_config_url` | `"https://github.com/my-org"` | Org URL → org-level runners; repo URL → repo-level |
| `runner_pools` | see example | At least one pool required |

---

## 2 — Set credentials

### PAT authentication (simpler, default)

```sh
# Option A — secrets file (recommended for persistent local use)
cp enterprise/secrets.tfvars.example enterprise/secrets.tfvars
$EDITOR enterprise/secrets.tfvars
# Set: github_token = "ghp_..."
# Required PAT scopes:
#   repo-level runners → repo
#   org-level runners  → manage_runners:org

# Option B — environment variable (CI/CD or one-off)
export TF_VAR_github_token=ghp_...
```

### GitHub App authentication (recommended for production)

```sh
$EDITOR enterprise/secrets.tfvars
# Set all four fields:
#   auth_type                   = "app"   ← also in enterprise.tfvars
#   github_app_id               = "123456"
#   github_app_installation_id  = "78901234"
#   github_app_private_key      = <<-EOT
#     -----BEGIN RSA PRIVATE KEY-----
#     ...
#     -----END RSA PRIVATE KEY-----
#   EOT
```

Also set `auth_type = "app"` in `enterprise.tfvars`.

---

## 3 — Deploy

```sh
# From the repo root:
make arc-apply

# Or directly from arc/:
make -f arc.mk arc-apply MODE=enterprise
```

`arc-apply` runs in order:
1. `terraform init`
2. chart download (cached after first run)
3. kubeconfig + cluster reachability check
4. `terraform apply`

---

## 4 — Verify

```sh
make arc-validate          # credentials, controller logs, scale set status
make arc-status            # Helm releases + controller pods
make arc-runners           # runner pods (appear only when jobs are queued)
make arc-logs              # tail controller logs
make arc-output            # Terraform outputs (includes runs-on labels)
```

To use the `runs-on` label in a workflow:

```yaml
jobs:
  build:
    runs-on: panoptes-arc   # value from arc-output → runner_pools[*].runner_scale_set_name
```

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `kubeconfig not found` | Wrong `kubeconfig_path` in `enterprise.tfvars` | Update path or `export KUBECONFIG=...` |
| `401 Bad credentials` | Token revoked or wrong scopes | Rotate token, update `enterprise/secrets.tfvars`, re-apply |
| `404` on registration token URL | `github_config_url` org/repo doesn't exist or App lacks permissions | Check URL and App installation |
| Controller pod running, no runners | `min_runners = 0` is expected; runners appear when jobs are dispatched | Trigger a workflow with `runs-on: <label>` |
| Scale set stuck in no state | Auth failure during controller reconcile | Check `make arc-logs` for error codes |

### Re-deploying after credential change

```sh
$EDITOR enterprise/secrets.tfvars   # update token
make arc-apply                       # Helm upgrade replaces the secret
make arc-validate                    # confirm 401 is gone
```
