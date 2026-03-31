# Speckit: Add a New Project

Use this speckit when onboarding a new locally-hosted project into the Panoptes
monorepo. Follow every step in order. Replace `<project>` with the project name
and `<lang>` with the technology (`dotnet`, `java`, or `python`).

---

## Prerequisites

- The target technology is already supported (composite actions exist under
  `organizations/Local-Actions/setup/setup-<lang>/` and `organizations/Local-Actions/build/build-<lang>/`).
- If the technology is new, ask the **DEVOPS_ENGINEER** to add the `organizations/Local-Actions/`
  entries and update the relevant reusable workflow in `organizations/Local-Core/reusables/` first.

---

## Step 1 — Scaffold the project directory

Create the standard project layout under `projects/<project>/`:

**Python**
```
projects/<project>/
├── .github/
│   └── workflows/      ← directory only, caller.yml added in Step 3
├── src/
│   └── <package>/
│       └── __init__.py
├── tests/
│   └── test_<package>.py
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
└── tests/<ProjectName>.Tests/
    └── <ProjectName>.Tests.csproj
```

---

## Step 2 — Create the caller in `organizations/Local-Core/callers/`

Create a real file at `organizations/Local-Core/callers/test-<project>/action.yml`.
This is the **source of truth**. The project will hold only a symlink to it.

```yaml
name: Build <Project> Project

on:
  push:
    paths:
      - "projects/<project>/**"
      - "organizations/Local-Actions/setup/setup-<lang>/**"
      - "organizations/Local-Actions/build/build-<lang>/**"
      - "organizations/Local-Core/reusables/**"
  pull_request:
    paths:
      - "projects/<project>/**"
      - "organizations/Local-Actions/setup/setup-<lang>/**"
      - "organizations/Local-Actions/build/build-<lang>/**"
      - "organizations/Local-Core/reusables/**"

jobs:
  build:
    uses: ./organizations/Local-Core/reusables/<reusable-workflow>.yml
    with:
      language: <lang>
      project_dir: projects/<project>
```

For **.NET**, also pass:
```yaml
      dotnet_project_path: src/<ProjectName>/<ProjectName>.csproj
      dotnet_test_project_path: tests/<ProjectName>.Tests/<ProjectName>.Tests.csproj
```

---

## Step 3 — Create the symlink in the project's `.github/workflows/` folder

The project must **not** contain a copy of the caller. Create a symlink instead:

```sh
mkdir -p projects/<project>/.github/workflows
ln -s ../../../../organizations/Local-Core/callers/test-<project>/action.yml \
      projects/<project>/.github/workflows/caller.yml
```

Verify the link resolves correctly:
```sh
ls -la projects/<project>/.github/workflows/caller.yml
# Expected: caller.yml -> ../../../../organizations/Local-Core/callers/test-<project>/action.yml

cat projects/<project>/.github/workflows/caller.yml
# Should print the caller content without errors
```

---

## Step 4 — Register in the monorepo CI matrix

Add a new job to `.github/workflows/matrix-build.yml`:

```yaml
  <project>:
    uses: ./org_core/reusables/reusable-build.yml
    needs: <previous-job>      # omit if no ordering requirement
    with:
      language: <lang>
      project_dir: projects/<project>
```

---

## Step 5 — Verify locally with Act

Run the new project workflow in isolation using `make` or `act` directly:

```sh
# Via Makefile (if a target exists)
make <project>

# Or directly with act
act push --workflows projects/<project>/.github/workflows/caller.yml \
         --artifact-server-path .outputs
```

Confirm the job succeeds and the build artifact appears under `.outputs/`.

---

## Checklist

- [ ] Project directory scaffolded under `projects/<project>/`
- [ ] `organizations/Local-Core/callers/test-<project>/action.yml` created (real file)
- [ ] `projects/<project>/.github/workflows/caller.yml` is a symlink to the caller above
- [ ] New job added to `.github/workflows/test-matrix.yml`
- [ ] Local Act run passes and artifact is present in `.outputs/`
