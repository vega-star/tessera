# Speckit: Reusable Workflows

The reusable workflow definitions live directly in the repository's root
`.github/workflows/` directory because GitHub Actions does not support reusable
workflows in subdirectories. This speckit remains alongside the Local-Core
templates and documents those root-level workflows.

---

## Architecture position

```
Caller (projects/.github/workflows/local-*.yml)
  └─▶  Reusable Workflow (.github/workflows/)
         └─▶  Composite Action (organizations/Local-Actions/)
```

Reusable workflows are never called directly from a project. Projects call them through the caller templates in `organizations/Local-Core/reusable-callers/`.

---

## Available workflows

### `.github/workflows/local-ci.yml` — Continuous Integration

Builds, tests, and scans a project. Accepts a `language` input and routes to the correct `build-<lang>` composite action.

**Inputs**

| Input | Required | Default | Description |
|---|---|---|---|
| `language` | yes | — | `dotnet`, `java`, `node`, or `python` |
| `language-version` | yes | — | SDK/runtime version (e.g. `8.0`, `21`, `3.12`) |
| `project-dir` | yes | `.` | Project root relative to workspace |
| `sonar-scan` | no | `true` | Whether to run SonarQube scan |
| `snyk-scan` | no | `true` | Whether to run Snyk SAST scan |

**Outputs**

| Output | Description |
|---|---|
| `artifact-name` | Name of the uploaded build artifact |
| `project-key` | Derived project key (`basename` of `project-dir`) |

**Secrets**

| Secret | Required when |
|---|---|
| `SONAR_TOKEN` | `sonar-scan: true` |
| `SNYK_TOKEN` | `snyk-scan: true` |

---

### `.github/workflows/local-cd.yml` — Continuous Deployment

Deploys a pre-built artifact to the local Kubernetes cluster via Helm, then runs an OWASP ZAP pen test.

**Inputs**

| Input | Required | Default | Description |
|---|---|---|---|
| `artifact-name` | yes | — | Artifact name from CI output |
| `project-key` | yes | — | Project identifier from CI output |
| `owasp-scan` | no | `true` | Whether to run OWASP ZAP pen test |

**Secrets**

| Secret | Required when |
|---|---|
| `ZAP_API_KEY` | `owasp-scan: true` |

---

## Adding support for a new language

1. Add `organizations/Local-Actions/build-<lang>/action.yml` (composite).
2. Add the language-specific build action to `organizations/Local-Actions/modular-build/action.yml`.
3. Keep reusable workflow definitions directly under `.github/workflows/`.
4. If the new language needs a different `language-version` format, document it in this speckit.
5. Update `definition.yaml` in `organizations/Local-Actions/self-update-local/` if the new language needs non-default callers.

---

## Naming convention

Local workflow files use the `local-` prefix to make it explicit they are for the local environment (Act + kind). If a workflow is intended for both local and enterprise, the enterprise version lives in the enterprise `[ENT]-Core` organization and does **not** carry the prefix.
