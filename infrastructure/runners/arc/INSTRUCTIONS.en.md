# ARC — Actions Runner Controller

**Language:** [Português (Brasil)](INSTRUCTIONS.md) | English

This directory contains the ARC v2 (scale-set mode) configuration. One
Terraform module and `arc.mk` support two deployment targets:

| Configuration | Cluster | Files |
|---|---|---|
| `MODE=local` (default) | Local kind cluster | `local/local.tfvars` and `local/secrets.tfvars` |
| `MODE=enterprise` | Any cluster reachable through kubeconfig | `enterprise/enterprise.tfvars` and `enterprise/secrets.tfvars` |

Use the corresponding `.example` files as templates. Do not commit
environment-specific files or credentials.

## Layout

```text
arc/
├── arc.mk
├── main.tf, variables.tf, outputs.tf, versions.tf
├── module/
├── local/
│   ├── local.tfvars.example
│   ├── secrets.tfvars.example
│   └── LOCAL_GUIDE.md
├── enterprise/
│   ├── enterprise.tfvars.example
│   ├── secrets.tfvars.example
│   └── ENTERPRISE_GUIDE.md
├── scripts/
└── charts/              # generated cache, ignored by Git
```

Both modes use the same module, charts, and observability targets. Local mode
preloads the controller image into kind; enterprise mode uses the image
available to the cluster.

## Deploy ARC locally

The kind cluster must be running:

```sh
make apply
cp infrastructure/runners/arc/local/local.tfvars.example \
  infrastructure/runners/arc/local/local.tfvars
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
# Review the settings and fill in credentials locally.
make arc-setup
make arc-validate
```

The root Makefile forwards `arc-*` targets to `arc.mk` with `MODE=local`.
See the [local guide](local/LOCAL_GUIDE.md) for configuration details.

## Use ARC on another cluster

Configure `enterprise/enterprise.tfvars` and
`enterprise/secrets.tfvars`. To avoid selecting local mode by mistake, run
`arc.mk` with an explicit mode:

```sh
make -C infrastructure/runners/arc -f arc.mk arc-apply MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-validate MODE=enterprise
```

See the [enterprise guide](enterprise/ENTERPRISE_GUIDE.md).

## Configuration and credentials

- `runner_pools` defines the scale sets and their `runs-on` labels.
- `github_config_url` selects the repository or organization that receives the
  runners.
- PATs and GitHub App credentials belong in `$(MODE)/secrets.tfvars` or
  environment variables.
- Do not add real `.tfvars` files, keys, tokens, or Terraform state to Git.

## Diagnostics

In local mode, use `make arc-status`, `make arc-runners`, `make arc-logs`,
`make arc-events`, `make arc-debug`, and `make arc-validate`. For enterprise
mode, run the same targets through `arc.mk` with `MODE=enterprise`.

Act does not dispatch jobs to ARC runners. Use `make dotnet`, `make java`,
`make java-medium`, or `make python` to run the samples locally with Act.
