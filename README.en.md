# Tessera — Modular Actions Testing Framework

**Language:** [Português (Brasil)](README.md) | English

Tessera is a boilerplate for developing, testing, and validating GitHub Actions
locally. It combines [Act](https://github.com/nektos/act), Terraform, container
images, and a local `kind` cluster so teams can validate changes before using
them in a shared environment.

The repository is a monorepo with sample projects in several languages and a
CI/CD pipeline made up of reusable workflows and actions.

## Repository layout

- `organizations/`: models the GitHub organizations that hold reusable actions
  and caller templates.
  - `Local-Actions/`: atomic composite actions such as `build-dotnet/`,
    `build-python/`, `modular-build/`, `deploy-via-helm/`, and `self-update-local/`.
  - `Local-Automation/`: administrative automation, including `manage-repos/`.
  - `Local-Core/`: canonical caller workflow templates.
    - `reusable-callers/.github/workflows/`: canonical project workflow callers.
- `.github/workflows/`: reusable `local-ci.yml` and `local-cd.yml` workflows,
  plus the monorepo matrix workflow.
- `projects/`: sample projects with source, tests, `repo.env`, and copies of
  the caller workflows.
- `infrastructure/`: Terraform, Docker images, a Helm chart, and runner
  infrastructure.
- `automation/`: operational scripts, the tool manifest, and speckits.
- `.github/agents/`: workspace agents for architecture, DevOps, and boilerplate
  maintenance.

## Pipeline architecture

```text
projects/<project>/.github/workflows/local-deploy-*.yml
  └─ .github/workflows/local-ci.yml
       └─ organizations/Local-Actions/modular-build/
            └─ organizations/Local-Actions/build-<language>/
```

Projects keep copies of the canonical caller workflows. Each project's
`repo.env` supplies `LANGUAGE`, `LANGUAGE_VERSION`, and `PROJECT_DIR` for local
Act runs.

The [matrix-build.yml](.github/workflows/matrix-build.yml) workflow calls the
reusable CI workflow for the sample projects. It is manually triggered; use
the Makefile targets below for local runs.

## Getting started

See `automation/env/pkglist` for the required tools. After installing Docker
and the project prerequisites:

```sh
make setup
make build
make matrix
```

To run an individual project:

```sh
make dotnet
make java
make java-medium
make python
```

The `make dotnet-dry`, `make java-dry`, and `make python-dry` targets inspect
Act runs without starting jobs. Build artifacts are saved under `.outputs/`.

To run a project workflow directly:

```sh
act workflow_dispatch \
  -W projects/dotnet/.github/workflows/local-deploy-dev.yml \
  --var-file projects/dotnet/repo.env
```

The [.actrc](.actrc) configures the local runner image and disables automatic
image pulls. Run `make build` to rebuild it or `make image-shell` to open a
shell in the image.

## Local infrastructure

The development cluster is provisioned with kind and Terraform in
`infrastructure/clusters/local/`. Root Make targets delegate to `local.mk`:

```sh
make init
make plan
make apply
make status
```

Use `make destroy` to remove Terraform-managed resources. Use
`make cluster-delete` to delete the kind cluster as well.

Tessera also includes an Actions Runner Controller (ARC) configuration in
`infrastructure/runners/arc/`. The local setup flow is:

```sh
make apply
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
# Fill in credentials locally; do not add the file to Git.
make arc-setup
make arc-validate
```

To use ARC with another cluster, configure the files under
`infrastructure/runners/arc/enterprise/` and invoke `arc.mk` with
`MODE=enterprise`. See the runner guides under `infrastructure/runners/`.

## Documentation

General guides are available in Portuguese, with an English version beside
each file (`*.en.md`). Agent files and speckits retain their own format.

## Security and configuration

- Never commit tokens, private keys, `secrets.tfvars`, or Terraform state.
- Use `.example` files as templates and provide credentials only through
  ignored local files or environment variables.
- Review Terraform plans before running destructive operations.
- Use self-hosted runners only with trusted repositories and workflows.
