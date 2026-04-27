# Panoptes - Modular Actions Testing Framework

Panoptes is a project intended to develop, test, and validate GitHub Actions **fully locally** using [Act from Nektos](https://github.com/nektos/act) coupled with Terraform, custom images, and more.

The goal of this framework is to enable rapid development and testing of GitHub Actions in a local environment before applying them to a live enterprise environment, which reduces the risk of introducing errors or disruptions on a secure production system when the environment is provided.

The repository is structured as a monorepo with multiple sample projects in different languages, all sharing a common CI pipeline defined via reusable GitHub Actions and workflows.

The infrastructure for testing the actions runs locally using Terraform and minikube.

## Repository layout

- `organizations/`: represents the GitHub organizations which contain the reusable actions and workflows. This is a logical structure to mirror how the code would be organized if it were actually published as GitHub Actions.
  - `Local-Actions/`: contains reusable composite actions for build and security steps, organized by concern (e.g. `build-dotnet/`, `snyk-sast/`, `sonarqube-ql/`).
  - `Local-Automation/`: contains workflows that automate platform operations, such as `manage-repos/` which provisions GitHub repositories via Terraform.
  - `Local-Core/`: contains reusable workflows that orchestrate the composite actions, as well as the caller files that trigger on project changes.
    - `reusable-workflows/`: shared `workflow_call` workflows (`ci/`, `cd/`, `modular-build-reusable/`).
    - `reusable-callers/`: source-of-truth caller files (`test-dotnet/`, `test-java/`, `test-python/`).
- `projects/`: contains sample projects in different languages, each with its own source code, tests, and a `.github/workflows/caller.yml` symlink pointing to the corresponding caller in `organizations/Local-Core/reusable-callers/`.

## Shared actions

- `organizations/Local-Actions/build-dotnet`
- `organizations/Local-Actions/build-python`
- `organizations/Local-Actions/build-java`
- `organizations/Local-Actions/build-node`
- `organizations/Local-Actions/deploy-via-helm`
- `organizations/Local-Actions/snyk-sast`, `snyk-init`, `owasp-pen-test`, `sonarqube-ql` (and more)

## Workflows

- `organizations/Local-Core/reusable-workflows/ci/action.yml`: reusable language-aware CI workflow (`workflow_call`)
- `organizations/Local-Core/reusable-workflows/cd/action.yml`: reusable CD workflow
- `.github/workflows/matrix-build/action.yml`: root matrix orchestrator calling the CI reusable workflow for all projects
- `organizations/Local-Core/reusable-callers/test-<project>/action.yml`: per-project entry points (source of truth)
- `projects/*/.github/workflows/caller.yml`: symlinks to the corresponding reusable-callers entry

## Run with Act

The makefile provides convenient targets for running the CI matrix, building the runner image, and managing artifacts.

Show available helpers:

	make help

Run full monorepo matrix:

	make matrix

Dry-run full matrix:

	make matrix-dry

Run only one language project workflow:

	make dotnet
	make python
	make java

Dry-run one language project workflow:

	make dotnet-dry
	make python-dry
	make java-dry

List jobs from matrix workflow:

	make list

Artifacts are exported to `.outputs` by default via `--artifact-server-path`.

To clean artifacts:

	make clean

## Runner image

The Makefile builds and uses the local runner image `panoptes/general-runner:1.0` from the root `Dockerfile`.

The `.actrc` file configures Act to use the local runner image and sets the artifact export path, change as needed.

Build or rebuild the runner image:

	make image-build
	make image-rebuild

Open a shell in the runner image:

	make image-shell

Remove the local runner image:

	make image-remove

You can override Makefile variables when needed, for example:

	make RUNNER_IMAGE=panoptes/general-runner:dev image-build
	make ARTIFACT_DIR=.outputs matrix

The local `.actrc` maps `ubuntu-latest` to `panoptes/general-runner:1.0` and disables auto-pull.

You can still execute Act directly if preferred, but Make targets are preconfigured with the same workflow paths and artifact settings.

## Path customization

The reusable workflow accepts optional input overrides for .NET pathing:

- `dotnet_project_path`
- `dotnet_test_project_path`

This makes it easy to change project folder layout without rewriting workflow logic.
