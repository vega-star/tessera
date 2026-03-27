# Panoptes

Simple .NET sample project for the Panoptes monorepo.

## Project layout

- `src/Panoptes/`
- `tests/Panoptes.Tests/`
- `workflows/build.yml`

The reusable workflow defaults to:

- `PROJECT_PATH=src/Panoptes/Panoptes.csproj`
- `TEST_PROJECT_PATH=tests/Panoptes.Tests/Panoptes.Tests.csproj`

If you move code to a different folder, change `dotnet_project_path` and `dotnet_test_project_path` inputs in `workflows/build.yml`.

## Run locally with Act

Run the push workflow event:

act push -W projects/dotnet/workflows/build.yml

Run the pull request workflow event:

act pull_request -W projects/dotnet/workflows/build.yml
