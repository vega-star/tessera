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

Run full monorepo matrix:

```bash
act push -W .github/workflows/ci-matrix.yml
```

Run only one language project workflow:

```bash
act push -W projects/dotnet/workflows/build.yml
act push -W projects/python/workflows/build.yml
act push -W projects/java/workflows/build.yml
```

To see the results of the build final artifact, you can use the parameter `--artifact-server-path` to specify a local path where the artifacts will be stored. For example:

```bash
act push -W .github/workflows/ci-matrix.yml --artifact-server-path .outputs/
```

The local `.actrc` maps `ubuntu-latest` to `panoptes/act-dotnet:8.0` and disables auto-pull.

Use the custom Dockerfile to add any additional tools needed by the GitHub Actions in the workflow, ensuring they are available when running locally with Act or in GitHub-hosted runners.

## Path customization

The reusable workflow accepts optional input overrides for .NET pathing:

- `dotnet_project_path`
- `dotnet_test_project_path`

This makes it easy to change project folder layout without rewriting workflow logic.
