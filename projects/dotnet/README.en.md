# Tessera .NET sample

**Language:** [Português (Brasil)](README.md) | English

A small .NET project used to validate the Tessera build pipeline.

## Layout

- `src/Tessera/`: sample application.
- `src/Tessera.Lib/`: shared library.
- `tests/Tessera.Tests/`: automated tests.
- `tessera.sln`: solution used by the build.
- `repo.env`: local project configuration for Act.

## Build and test locally

```sh
dotnet test projects/dotnet/tessera.sln
```

## Run the workflow with Act

```sh
act workflow_dispatch \
  -W projects/dotnet/.github/workflows/local-deploy-dev.yml \
  --var-file projects/dotnet/repo.env
```
