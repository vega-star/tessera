# Speckit: Local-Actions — Composite Actions

This folder is the **atomic layer** of the Tessera CI pipeline. Each subdirectory is a GitHub Actions composite action that does exactly one job (set up a runtime, run a build, scan code, etc.). Workflow orchestration belongs in `.github/workflows/`.

---

## Modularization rationale

The pipeline is split into three layers to keep each concern isolated and independently testable:

| Layer | Location | Responsibility |
|---|---|---|
| **Composite actions** | `Local-Actions/` | Atomic steps (setup, build, scan, deploy) |
| **Reusable workflows** | `.github/workflows/` | Orchestrate composite actions via `workflow_call` |
| **Caller workflows** | `Local-Core/reusable-callers/` | Project entry points that call reusable workflows |

Composite actions are consumed **only** by reusable workflows. They are never called directly from a project.

---

## Available actions

### Build actions

| Action | Description |
|---|---|
| `build-dotnet/` | Restore, build, test, and upload artifact for a .NET solution |
| `build-java/` | Compile, test, and upload artifact for a Maven Java project |
| `build-node/` | Install, build, test, and upload artifact for a Node.js project |
| `build-python/` | Install dependencies, run pytest, and upload artifact for a Python project |

### Security actions

| Action | Description |
|---|---|
| `snyk-init/` | Authenticate Snyk CLI with a token |
| `snyk-sast/` | Run Snyk static analysis (SAST) on the project source |
| `sonarqube-init/` | Authenticate and configure the SonarQube scanner |
| `sonarqube-ql/` | Run SonarQube code quality scan and upload results |
| `owasp-init/` | Start and health-check an OWASP ZAP instance |
| `owasp-pen-test/` | Run a ZAP active scan against a deployed URL |

### Deployment actions

| Action | Description |
|---|---|
| `deploy-via-helm/` | Package a Docker image and deploy it to the local Kubernetes cluster via Helm |

### Build orchestration

| Action | Description |
|---|---|
| `modular-build/` | Fan-out build action: routes to the correct `build-<lang>` action based on `language` input |

### Self-update actions

| Action | Description |
|---|---|
| `self-update/` | Enterprise-only: syncs callers from `[ENT]-Core/reusable-callers` into calling repos via GitHub API |
| `self-update-local/` | Monorepo-local: syncs callers from `organizations/Local-Core/reusable-callers/` into project dirs without API access |

---

## Usage examples

### Calling a build action from a reusable workflow

```yaml
# In .github/workflows/local-ci.yml
- name: Build .NET
  if: inputs.language == 'dotnet'
  uses: ./organizations/Local-Actions/build-dotnet
  with:
    language-version: ${{ inputs.language-version }}
    project-dir: ${{ inputs.project-dir }}
```

### Calling a security action from a reusable workflow

```yaml
- name: SonarQube Init
  if: inputs.sonar-scan == true
  uses: ./organizations/Local-Actions/sonarqube-init
  with:
    sonar_host_url: ${{ env.SONAR_HOST_URL }}:${{ env.SONAR_HOST_PORT }}
    sonar_token: ${{ secrets.SONAR_TOKEN }}
    project_key: ${{ steps.project-key.outputs.key }}

- name: SonarQube Scan
  if: inputs.sonar-scan == true
  uses: ./organizations/Local-Actions/sonarqube-ql
  with:
    project_key: ${{ steps.project-key.outputs.key }}
    project_dir: ${{ inputs.project-dir }}
```

### Using modular-build as a language-agnostic shortcut

```yaml
- name: Modular Build
  uses: ./organizations/Local-Actions/modular-build
  with:
    language: ${{ inputs.language }}
    language-version: ${{ inputs.language-version }}
    project-dir: ${{ inputs.project-dir }}
```

---

## Creating a new composite action

1. Create `organizations/Local-Actions/<action-name>/action.yml` with `runs.using: composite`.
2. Every `run` step **must** declare `shell: bash`.
3. Expose required configuration via `inputs`. Pass them through from the reusable workflow.
4. If it is a language build, add it to `modular-build/action.yml`; otherwise, call it from the relevant workflow in `.github/workflows/`.

```yaml
# Minimal composite action template
name: My Action
description: Does one specific thing.
author: vega-star

inputs:
  some-input:
    description: Description of the input
    required: true

runs:
  using: composite
  steps:
    - name: Do the thing
      shell: bash
      run: |
        echo "Doing the thing with ${{ inputs.some-input }}"
```

> **Do not** add orchestration logic here. If you need to call multiple actions in sequence or handle conditionals based on language, that belongs in a reusable workflow.
