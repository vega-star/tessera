# Self Update (Local)

**Language:** [Português (Brasil)](README.md) | English

The local variant of the [Self Update](../self-update/) action. It syncs caller
workflows from `organizations/Local-Core/reusable-callers/` into a project's
`.github/workflows/` directory. It uses checksum comparison and file copies;
no GitHub API, cross-repository token, or GitHub App is required.

## Differences from the enterprise version

| Aspect | Self Update | Self Update (Local) |
|---|---|---|
| Caller source | GitHub API (`[ENT]-Core/reusable-callers`) | Local monorepo path |
| Authentication | `callers-token` | None |
| Commit and push | Yes | CI only; skipped in Act (`ACT=true`) |
| Scope | Cross-repository | Monorepo |

## Inputs

| Input | Required | Description |
|---|---|---|
| `language` | Yes | Project language: `dotnet`, `java`, `node`, or `python` |
| `project-dir` | Yes | Path relative to the monorepo root (e.g. `projects/dotnet`) |

## How it works

1. Reads `definition.yaml` to resolve the callers required for the language.
2. Compares each canonical caller with the files in
   `projects/<project>/.github/workflows/`.
3. Copies files that are missing or have a different checksum.
4. Creates a commit in CI. Local Act runs do not create commits.

## Manual run

Each project should contain `local-self-update.yml`, distributed by this
action. To sync manually:

```sh
act push -W projects/<project>/.github/workflows/local-self-update.yml \
  --var-file projects/<project>/repo.env
```
