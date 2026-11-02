# Self-hosted GitHub Actions runners

**Language:** [Português (Brasil)](ABOUT_SELF_HOSTING.md) | English

Tessera offers two options for running GitHub Actions jobs on runners you
manage:

| Option | Deployment | Scaling | Best for |
|---|---|---|---|
| Single runner | Docker container | Manual | Development and small pipelines |
| ARC | Kubernetes with automatic scaling | Based on the job queue | Multiple projects and teams |

Use self-hosted runners only with trusted repositories and workflows.

## Option 1: single Docker runner

The individual runner runs in a Docker container. From the repository root:

```sh
make build
make runner-build
make runner-start \
  GITHUB_URL=https://github.com/<organization>/<repository> \
  RUNNER_TOKEN=<registration-token>
```

Create a short-lived token in the repository or organization settings,
according to the scope selected by `GITHUB_URL`. Never store the token in the
repository.

Use `make runner-status`, `make runner-logs`, and `make runner-stop` to monitor
and stop the runner.

## Option 2: Actions Runner Controller (ARC)

ARC runs ephemeral runners on Kubernetes and supports multiple pools. Tessera
uses one Terraform module in [`arc/`](arc/) with two configurations.

### Local ARC

Local mode uses the kind cluster created in `infrastructure/clusters/local/`:

```sh
make apply
cp infrastructure/runners/arc/local/local.tfvars.example \
  infrastructure/runners/arc/local/local.tfvars
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
# Edit the local files with the required values and credentials.
make arc-setup
make arc-validate
```

Read the [local ARC guide](arc/local/LOCAL_GUIDE.md) before deployment.

### ARC on another cluster

Configure the files under `infrastructure/runners/arc/enterprise/` and run the
module Makefile with an explicit mode:

```sh
make -C infrastructure/runners/arc -f arc.mk arc-apply MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-validate MODE=enterprise
```

Read the [enterprise ARC guide](arc/enterprise/ENTERPRISE_GUIDE.md).

## Security

- Do not use self-hosted runners with public repositories or untrusted pull
  requests.
- Docker socket access grants broad control over the daemon; restrict it to
  trusted workflows.
- Keep tokens and private keys in ignored local files or a secret manager.
- Prefer a GitHub App for ARC when credentials must be managed continuously.

## Navigation

| Solution | Reference guide | Key files |
|---|---|---|
| Docker runner | [speckit.runner.md](self-host/speckit.runner.md) | `self-host/runner.dockerfile`, `self-host/runner-entrypoint.sh` |
| Local ARC | [speckit.arc.md](arc/speckit.arc.md) | `arc/local/local.tfvars.example`, `arc/main.tf` |
| Enterprise ARC | [speckit.arc.md](arc/speckit.arc.md) | `arc/enterprise/enterprise.tfvars.example`, `arc/main.tf` |

For diagnostics, use `make runner-logs` for the Docker runner or
`make arc-debug` for local ARC. For enterprise mode, run `arc-debug` with
`MODE=enterprise` from the module directory.
