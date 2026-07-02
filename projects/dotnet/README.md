# Panoptes

Simple .NET sample project for the Panoptes monorepo.

## Project layout

- `src/Panoptes/`
- `tests/Panoptes.Tests/`
- `repo.env` — local variables: `LANGUAGE=dotnet`, `LANGUAGE_VERSION=8.0`, `PROJECT_DIR=projects/dotnet`

## Run locally with Act

Run the on-demand deploy workflow:

```sh
act push -W projects/dotnet/.github/workflows/local-deploy-dev.yml \
         --var-file projects/dotnet/repo.env
```
