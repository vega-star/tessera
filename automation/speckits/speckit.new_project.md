# Speckit: Add a New Project

Use this speckit when onboarding a new locally-hosted project into the Panoptes
monorepo. Follow every step in order. Replace `<project>` with the project name
and `<lang>` with the technology (`dotnet`, `java`, or `python`).

---

## Prerequisites

- The target technology is already supported (composite actions exist under
  `organizations/Local-Actions/build-<lang>/`).
- If the technology is new, ask the **DEVOPS_ENGINEER** to add the `organizations/Local-Actions/`
  entry and update the relevant reusable workflow in `organizations/Local-Core/reusable-workflows/` first.

---

## Step 1 — Scaffold the project directory

Create the standard project layout under `projects/<project>/`:

**Python**
```
projects/<project>/
├── .github/
│   └── workflows/      ← directory only, callers added in Step 3
├── src/
│   └── <package>/
│       └── __init__.py
├── tests/
│   └── test_<package>.py
├── repo.env            ← repository-level variables (Step 2)
└── pyproject.toml
```

**Java**
```
projects/<project>/
├── .github/
│   └── workflows/
├── src/
│   ├── main/java/io/panoptes/
│   └── test/java/io/panoptes/
├── repo.env
└── pom.xml
```

**.NET**
```
projects/<project>/
├── .github/
│   └── workflows/
├── src/<ProjectName>/
│   ├── <ProjectName>.csproj
│   └── Program.cs
├── tests/<ProjectName>.Tests/
│   └── <ProjectName>.Tests.csproj
├── repo.env
└── <ProjectName>.sln
```

---

## Step 2 — Create `repo.env`

Every project must have a `repo.env` at its root. This file simulates GitHub
repository variables (`vars.*`) when running locally with Act.

```env
# Repository-level variables that simulate GitHub repository vars (vars.*) in Act.
# Loaded via --var-file when running with Act. See Makefile targets.

LANGUAGE=<lang>
LANGUAGE_VERSION=<version>
PROJECT_DIR=projects/<project>
```

Examples by language:

| Language | `LANGUAGE` | `LANGUAGE_VERSION` |
|---|---|---|
| .NET | `dotnet` | `8.0` |
| Java | `java` | `21` |
| Python | `python` | `3.12` |

---

## Step 3 — Copy caller workflows into the project

Projects receive generic caller workflows from
`organizations/Local-Core/reusable-callers/.github/workflows/`. Copy each caller
into the project's `.github/workflows/` directory:

```sh
mkdir -p projects/<project>/.github/workflows

for f in organizations/Local-Core/reusable-callers/.github/workflows/*.yml; do
  cp "$f" "projects/<project>/.github/workflows/$(basename $f)"
done
```

Verify the files are present:
```sh
ls projects/<project>/.github/workflows/
# Expected: local-deploy-dev.yml  local-deploy-release.yml  local-self-update.yml
```

> These copies are kept in sync automatically by `self-update-local` whenever
> a canonical caller is updated. See `organizations/Local-Actions/self-update-local/`.

---

## Step 4 — Register in the monorepo CI matrix

Add a new entry to the matrix in `.github/workflows/matrix-build/action.yml`:

```yaml
          - language: <lang>
            language_version: "<version>"
            project_dir: projects/<project>
```

For **.NET**, also include:
```yaml
            dotnet_project_path: src/<ProjectName>/<ProjectName>.csproj
            dotnet_test_project_path: tests/<ProjectName>.Tests/<ProjectName>.Tests.csproj
```

---

## Step 5 — Add Makefile targets

Add per-project `make` targets so developers can run the project workflow in
isolation. Open the root `Makefile` and add:

```makefile
<PROJECT>_WORKFLOW ?= projects/<project>/.github/workflows/local-deploy-dev.yml

<project>:
	$(ACT) push -W $(<PROJECT>_WORKFLOW) --var-file projects/<project>/repo.env

<project>-dry:
	$(ACT) push -W $(<PROJECT>_WORKFLOW) --var-file projects/<project>/repo.env -n
```

---

## Step 6 — Verify locally with Act

Run the new project workflow in isolation:

```sh
# Via Makefile target (after Step 5)
make <project>

# Or directly with act
act push -W projects/<project>/.github/workflows/local-deploy-dev.yml \
         --var-file projects/<project>/repo.env
```

Confirm the job succeeds and the build artifact appears under `.outputs/`.

---

## Checklist

- [ ] Project directory scaffolded under `projects/<project>/`
- [ ] `projects/<project>/repo.env` created with `LANGUAGE`, `LANGUAGE_VERSION`, `PROJECT_DIR`
- [ ] `projects/<project>/.github/workflows/` contains all three `local-*.yml` callers
- [ ] New entry added to the matrix in `.github/workflows/matrix-build/action.yml`
- [ ] Makefile targets added for the new project
- [ ] Local Act run passes and artifact is present in `.outputs/`

