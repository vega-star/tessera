# ARC — Actions Runner Controller

This directory manages ARC v2 (scale-set mode) deployments. A single shared
Terraform module and one Makefile cover two independent deployment targets,
selected via the `MODE` variable.

---

## Local vs Enterprise — what is different

| Concern | `MODE=local` | `MODE=enterprise` |
|---|---|---|
| Target cluster | Local kind cluster (`make apply`) | Any cluster via kubeconfig — **can also target kind** |
| tfvars file | `local/local.tfvars` (gitignored, fill from `local.tfvars.example`) | `enterprise/enterprise.tfvars` (gitignored, fill from `enterprise.tfvars.example`) |
| Secrets file | `local/secrets.tfvars` (gitignored) | `enterprise/secrets.tfvars` (gitignored) |
| Auth supported | PAT or GitHub App | PAT or GitHub App |
| Controller image | Pre-loaded into kind by Make (auto-detected) | Pulled by in-cluster containerd |
| Cluster pre-check | Validates kind cluster is up + kubeconfig | Validates kubeconfig file + `kubectl get nodes` |
| Image pre-load | `arc-load-images` (kind auto-detected, skipped for non-kind) | Skipped automatically (non-kind context) |

> **Both modes are functionally equivalent when targeting the same cluster.** `MODE=` is purely a config-directory selector. Enterprise mode can target the local kind cluster by setting `kubeconfig_path = "../../clusters/local/.kube/config"` and `kube_context = "kind-panoptes-local"` — image pre-loading will still be skipped since `_KIND_CLUSTER` is derived from `kube_context`. Use `MODE=local` for the full local setup experience including image pre-loading.

Everything else — the Terraform module, Helm charts, chart download, and all
observability targets — is shared.

---

## File layout

```
arc/
├── arc.mk                       — unified Makefile (MODE=local|enterprise)
├── main.tf                      — Helm provider + module call
├── variables.tf / outputs.tf    — Terraform I/O
├── module/                      — shared Terraform module
│   ├── main.tf                  — helm_release resources
│   ├── variables.tf
│   └── outputs.tf
├── local/                       — local-mode config
│   ├── local.tfvars             — gitignored; copy from local.tfvars.example
│   ├── local.tfvars.example     — local template (kind cluster, real project values)
│   ├── secrets.tfvars           — gitignored PAT / App credentials for local mode
│   ├── secrets.tfvars.example   — credentials template
│   └── LOCAL_GUIDE.md
├── enterprise/                  — enterprise-mode config
│   ├── enterprise.tfvars        — gitignored; copy from enterprise.tfvars.example
│   ├── enterprise.tfvars.example — enterprise template (any cluster)
│   ├── secrets.tfvars           — gitignored PAT / App credentials for enterprise
│   ├── secrets.tfvars.example   — credentials template
│   └── ENTERPRISE_GUIDE.md
├── charts/                      — cached .tgz files (gitignored, re-downloadable)
└── scripts/                     — helper scripts (image pre-loading, ghcr auth)
```

> **All `.tfvars` files are gitignored.** Copy from the `.example` file in the relevant subdirectory and fill in your values.

> **Secrets are always in `$(MODE)/secrets.tfvars`**, never at the root of `arc/`.
> The Makefile resolves `SECRETS_TFVARS = $(MODE)/secrets.tfvars` automatically.

---

## Managing both modes

The two modes share one Terraform root (`arc/`). Terraform workspaces keep
their state separate:

| MODE | Terraform workspace | State key |
|---|---|---|
| `local` | `default` | `terraform.tfstate` |
| `enterprise` | `default` | `terraform.tfstate` |

Both run from the same `arc/` directory; the active tfvars (`local.tfvars` or
`enterprise.tfvars`) drives all differences. You can deploy and maintain both
simultaneously as long as they target different clusters.

If you need to switch between modes, always run with the explicit flag:

```sh
make arc-apply MODE=local
make arc-apply MODE=enterprise
```

Omitting `MODE` defaults to `local` (safe for day-to-day local work).

---

## Quick reference

```sh
# Local
make arc-local-setup              # one-shot: charts + images + apply
make arc-local-validate           # verify GitHub auth + listener health
make arc-local-logs               # tail controller logs

# Enterprise
make arc-apply                    # deploy (MODE=enterprise is the root default)
make arc-validate                 # verify credentials + scale sets
make arc-logs                     # tail controller logs
```

Mode-specific guides:
- Local    → `local/LOCAL_GUIDE.md`
- Enterprise → `enterprise/ENTERPRISE_GUIDE.md`
