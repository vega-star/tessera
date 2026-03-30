# Panoptes

Panoptes is a monorepo starter kit to validate GitHub Actions locally with Act across multiple languages.

## Repository layout

- `actions/`: reusable composite actions shared by all projects
- `.github/workflows/`: reusable and orchestration workflows
- `projects/dotnet/`: .NET sample app + tests
- `projects/python/`: Python sample package + tests
- `projects/java/`: Java/Maven sample + tests

## Shared actions

- `actions/setup-dotnet`
- `actions/setup-python`
- `actions/setup-java`

## Workflows

- `.github/workflows/reusable-build.yml`: reusable language-aware workflow (`workflow_call`)
- `.github/workflows/ci-matrix.yml`: root orchestrator calling reusable workflow for all projects
- `projects/*/workflows/build.yml`: project-focused entry points calling the same reusable workflow

## Run with Act

The Makefile is the recommended entrypoint for local CI runs.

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
