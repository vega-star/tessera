# Self Update (Local)

Local-only variant of the [Self Update](../self-update/) action. Syncs caller workflow files from `organizations/Local-Core/reusable-callers/` into a project's `.github/workflows/` directory, using checksum comparison and direct file copies — no GitHub API, no cross-repo tokens, no GitHub App required.

## Differences from Self Update (Enterprise)

| Aspect | Self Update | Self Update (Local) |
|---|---|---|
| Source of callers | GitHub API (`[ENT]-Core/reusable-callers`) | Local path (`organizations/Local-Core/reusable-callers/`) |
| Auth required | `callers-token` (cross-org PAT or App) | None |
| Commit/push | Always | Only in CI — skipped in Act (`ACT=true`) |
| Scope | Cross-repository | Monorepo only |

## Inputs

| Input | Required | Description |
|---|---|---|
| `language` | yes | Project language: `dotnet`, `java`, `node`, or `python` |
| `project-dir` | yes | Project path relative to monorepo root (e.g. `projects/dotnet`) |

## How it works

1. Reads `definition.yaml` to resolve which callers are required for the given language.
2. Compares each required caller in `organizations/Local-Core/reusable-callers/.github/workflows/` against the project's `.github/workflows/`.
3. Copies any file that is missing or has a different checksum.
4. Commits the changes when running in CI. Skipped when running via Act locally.

## Triggering via local-self-update.yml

Each project should include `local-self-update.yml` (distributed by this action) in its `.github/workflows/`. That workflow triggers automatically when `reusable-callers` changes and calls this action with `vars.LANGUAGE` and `vars.PROJECT_DIR` from the project's `repo.env`.

To manually sync callers for a project, run:

```sh
act push -W projects/<project>/.github/workflows/local-self-update.yml \
         --var-file projects/<project>/repo.env
```
