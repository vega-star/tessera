# Speckit: Local-Core/reusable-workflows — Reusable Workflows

This folder contains the **orchestration layer** of the Panoptes CI/CD pipeline. Each file is a `workflow_call` reusable workflow that coordinates composite actions from `organizations/Local-Actions/`. Logic belongs here if it spans multiple actions or needs to conditionally run steps based on language.

---

## Architecture position

```
Caller (projects/.github/workflows/local-*.yml)
  └─▶  Reusable Workflow (this folder)
         └─▶  Composite Action (organizations/Local-Actions/)
```

Reusable workflows are never called directly from a project. Projects call them through the caller templates in `organizations/Local-Core/reusable-callers/`.

---

## Available workflows

### `local-ci.yml` — Continuous Integration

Builds, tests, and scans a project. Accepts a `language` input and routes to the correct `build-<lang>` composite action.

**Inputs**

| Input | Required | Default | Description |
|---|---|---|---|
| `language` | yes | — | `dotnet`, `java`, `node`, or `python` |
| `language-version` | yes | — | SDK/runtime version (e.g. `8.0`, `21`, `3.12`) |
| `project-dir` | yes | `.` | Project root relative to workspace |
| `sonar-scan` | no | `true` | Whether to run SonarQube scan |
| `snyk-scan` | no | `true` | Whether to run Snyk SAST scan |
| `modular-build-strategy` | no | `action` | `action` (composite) or `reusable` (legacy) |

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

### `local-cd.yml` — Continuous Deployment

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
2. In `local-ci.yml`, add a new step guarded by `if: inputs.language == '<lang>'` that calls the new composite action.
3. If the new language needs a different `language-version` format, document it in this speckit.
4. Update `definition.yaml` in `organizations/Local-Actions/self-update-local/` if the new language needs non-default callers.

---

## Naming convention

Workflow files in this folder use the `local-` prefix to make it explicit they are for the local environment (Act + minikube). If a workflow is intended for both local and enterprise, the enterprise version lives in the enterprise `[ENT]-Core` organization and does **not** carry the prefix.
