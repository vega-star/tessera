# Speckit: Local-Automation — Platform Automation Workflows

This organization is the **DevOps operations toolkit** for the Tessera platform. It contains workflows that manage the organisation's infrastructure and tooling at an administrative level — repository lifecycle, team management, board updates, and bulk configuration changes. These workflows are **unrelated to product CI/CD pipelines** and are not accessible to developers or non-authorised personnel.

---

## Purpose and scope

`[ENT]-Automation` hosts workflows that act on the organisation itself rather than on any individual product. A workflow belongs here if it:

- Creates, archives, or deletes repositories
- Manages teams, permissions, or access controls
- Provisions or updates shared configuration across multiple repositories
- Reports operational metrics or audit data to external boards
- Performs bulk changes across the organisation (e.g. rolling out a new branch protection rule, updating an Actions variable on all repos)

A workflow does **not** belong here if it builds, tests, or deploys a product — those belong in `[ENT]-Core`.

---

## Access control

Access to this organisation and its workflows is **restricted to the DevOps team** and explicitly cleared personnel. Developers and product teams have no visibility into these workflows. In a real enterprise deployment:

- The organisation should not appear in the org list for developers.
- Workflow dispatch triggers require a team-scoped environment with mandatory reviewers.
- Any GitHub App used by these workflows should have its private key stored at the enterprise level, not the org level.

---

## Workflow categories

### Repository lifecycle (`manage-repos/`)

Provisions, updates, and tears down GitHub repositories inside an enterprise organisation using Terraform. Authenticated via a GitHub App — no personal access tokens.

Operations covered:
- **Create** — scaffolds the repo with CODEOWNERS, starter workflows (from `reusable-callers`), branch protection rulesets, and per-environment deployment rules (DEV / HML / PRD)
- **Destroy** — safely removes a repository after confirmation

See [manage-repos/README.md](./manage-repos/README.md) for full wiring details.

### Future categories (examples)

| Category | Example workflows |
|---|---|
| Team / access management | Sync team membership from an HRIS export; rotate deploy keys |
| Board & reporting | Post sprint metrics to a project board; generate compliance audit reports |
| Bulk config | Roll out a new required status check to all repos; update `LANGUAGE_VERSION` across a fleet |
| Incident management | Archive or lock repositories during a security incident |

---

## Conventions

- **`[ENT]` placeholder** — every hardcoded enterprise-specific value (org name, team slug, AWS region, etc.) must be wrapped in `[ENT]`/`[ent]`. The `DEVOPS_ENGINEER` agent audits these values and only replaces them after the user confirms the target values; `PROJECT_MAINTAINER` verifies repository-wide consistency.
- **Workflow dispatch only** — automation workflows must never trigger automatically on `push` or `pull_request`. Every workflow should require an explicit `workflow_dispatch` with well-typed inputs.
- **Audit trail** — use `run-name:` and job summaries to make every execution clearly traceable in the Actions log.
- **No inline secrets** — all tokens must come from environment-level secrets or a GitHub App. Never hardcode credentials or pass them as plain inputs.
