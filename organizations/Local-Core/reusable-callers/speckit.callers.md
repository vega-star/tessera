# Speckit: Local-Core/reusable-callers — Caller Workflow Templates

This folder is the **source of truth** for all caller workflow files distributed to projects. Each `.yml` file under `.github/workflows/` here is a generic, parameterised caller that gets copied into every project's `.github/workflows/` directory by `self-update-local`.

---

## Architecture position

```
reusable-callers/.github/workflows/  ← canonical templates (this folder)
  │   local-deploy-dev.yml
  │   local-deploy-release.yml
  │   local-self-update.yml
  │
  └─▶  projects/<project>/.github/workflows/  ← copies (managed by self-update-local)
           local-deploy-dev.yml
           local-deploy-release.yml
           local-self-update.yml
```

Projects hold **file copies**, not symlinks. `self-update-local` detects and applies differences whenever a canonical caller is changed.

---

## Caller files

| File | Trigger | Description |
|---|---|---|
| `local-deploy-dev.yml` | `workflow_dispatch` | Builds the project and deploys to the local cluster on demand |
| `local-deploy-release.yml` | `push` to `main` / `release/**` | Full CI build + deploy on every release push |
| `local-self-update.yml` | `push` to `main`/`unstable` when `reusable-callers/**` changes | Syncs this caller set into the project using `self-update-local` |

---

## How callers are parameterised

Callers do not hard-code the project language, version, or directory. They read from GitHub repository variables, which are simulated locally by `repo.env`:

| Variable | Source | Example |
|---|---|---|
| `vars.LANGUAGE` | `repo.env` → `LANGUAGE=` | `dotnet` |
| `vars.LANGUAGE_VERSION` | `repo.env` → `LANGUAGE_VERSION=` | `8.0` |
| `vars.PROJECT_DIR` | `repo.env` → `PROJECT_DIR=` | `projects/dotnet` |

When running with Act, pass `--var-file projects/<project>/repo.env` to load these vars. The Makefile targets do this automatically.

---

## Adding a new caller

1. Create the `.yml` file here under `.github/workflows/`.
2. Add its filename to `organizations/Local-Actions/self-update-local/definition.yaml` under `default:` (or under a specific `languages.<lang>:` entry if it is language-specific).
3. Run `self-update-local` (or the `make self-update-<project>` target) to propagate it to all projects.

---

## Naming convention

All caller files use the `local-` prefix to distinguish local-only workflows from their enterprise equivalents. This makes the scope obvious at a glance when inspecting a project's `.github/workflows/` directory.

> **Do not** add orchestration logic to callers. A caller's only job is to invoke a reusable workflow with the correct inputs. All logic belongs in `organizations/Local-Core/reusable-workflows/` or deeper in `organizations/Local-Actions/`.
