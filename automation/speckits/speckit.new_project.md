# Speckit: Add a New Project

Use this guide to add a sample project to the Tessera monorepo. Follow the
existing project layout and confirm each referenced path exists before wiring
it into CI.

## Current project conventions

Each supported sample is under `projects/<project>/` and has:

- `repo.env` containing `LANGUAGE`, `LANGUAGE_VERSION`, and `PROJECT_DIR`.
- A project-specific `.github/workflows/` directory with copies of the three
  canonical caller workflows.
- Source, tests, and the language's build metadata.

The current samples are .NET (`projects/dotnet`), Java (`projects/java` and
`projects/java-medium`), and Python (`projects/python`). Their build actions
are in `organizations/Local-Actions/build-<language>/`.

## Step 1 — Create the project layout

Use the layout appropriate to the language:

**Python**

```text
projects/<project>/
├── .github/workflows/
├── src/<package>/
├── tests/
├── repo.env
└── pyproject.toml
```

The existing Python sample uses `src/tessera_py/`.

**Java**

```text
projects/<project>/
├── .github/workflows/
├── src/main/java/io/<namespace>/
├── src/test/java/io/<namespace>/
├── repo.env
└── pom.xml
```

The Tessera samples use the package `io.tessera`.

**.NET**

```text
projects/<project>/
├── .github/workflows/
├── src/<ProjectName>/<ProjectName>.csproj
├── tests/<ProjectName>.Tests/<ProjectName>.Tests.csproj
├── repo.env
└── <ProjectName>.sln
```

The .NET build action discovers exactly one `.sln` file under the project
directory. Keep the solution and all referenced projects inside that directory.

## Step 2 — Add `repo.env`

```env
LANGUAGE=<language>
LANGUAGE_VERSION=<version>
PROJECT_DIR=projects/<project>
```

Use a version supported by the corresponding build action. Current examples:

| Language | `LANGUAGE` | Example version |
|---|---|---|
| .NET | `dotnet` | `8.0.x` |
| Java | `java` | `21` |
| Python | `python` | `3.12` |

## Step 3 — Add the caller workflows

Copy all canonical caller files from
`organizations/Local-Core/reusable-callers/.github/workflows/` into
`projects/<project>/.github/workflows/`:

```sh
mkdir -p projects/<project>/.github/workflows
cp organizations/Local-Core/reusable-callers/.github/workflows/*.yml \
  projects/<project>/.github/workflows/
```

The expected files are `local-deploy-dev.yml`, `local-deploy-release.yml`, and
`local-self-update.yml`. Use copies, not symlinks; `self-update-local` keeps
project copies in sync.

## Step 4 — Register the project in the matrix

Add an entry to the `include` list in
`.github/workflows/matrix-build.yml`:

```yaml
          - language: <language>
            language-version: "<version>"
            project-dir: projects/<project>
```

The matrix calls
`.github/workflows/local-ci.yml`.
Use the existing hyphenated input names exactly. The .NET action resolves the
solution itself; do not add unused project-path overrides.

## Step 5 — Add Makefile targets

Follow the existing project targets in the root `Makefile`. Add the workflow
path variable, run target, dry-run target, and `.PHONY` entries. Every target
must invoke the project's `local-deploy-dev.yml` and load its `repo.env`.

## Step 6 — Validate the project

Run the language build and tests, then exercise the workflow:

```sh
make matrix
act workflow_dispatch \
  -W projects/<project>/.github/workflows/local-deploy-dev.yml \
  --var-file projects/<project>/repo.env
```

Confirm the expected build artifact is created under `.outputs/`. Do not
silently skip a failed build or workflow step.

## Checklist

- [ ] Source, tests, and build metadata are inside `projects/<project>/`.
- [ ] `repo.env` has the correct language, version, and project directory.
- [ ] All three caller files are present and match the canonical templates.
- [ ] The project is included in `.github/workflows/matrix-build.yml`.
- [ ] Makefile targets and `.PHONY` entries are wired to existing paths.
- [ ] The project builds and tests pass.
- [ ] The local Act workflow succeeds and produces its artifact.
