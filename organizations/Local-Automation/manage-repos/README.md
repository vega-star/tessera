# manage-repos

Terraform-backed GitHub Actions workflows for provisioning repositories inside a GitHub organisation.
A **GitHub App** authenticates all Terraform operations — no personal access tokens are written to state.

---

## How it works

```
workflow_dispatch
  └── create-repo.yml / destroy-repo.yml
        ├── actions/create-github-app-token   (target org)
        ├── actions/create-github-app-token   ([ENT]-Core — to read reusable-callers)
        ├── Terraform init / workspace select
        └── Terraform apply / destroy
              ├── github_repository
              ├── github_branch_default
              ├── github_repository_file  (CODEOWNERS, workflows, Helm chart)
              ├── github_repository_environment  (DEV / HML / PRD)
              ├── github_repository_ruleset  (branch push protection + CodeQL)
              └── github_actions_variable  (LANGUAGE, LANGUAGE_VERSION, IMAGE_NAME, AWS_REGION)
```

---

## [ENT] placeholder convention

Fields marked `[ENT]` / `[ent]` are **enterprise-specific** and must be replaced before deploying to a
real organisation.  The table below lists every value in this module that is **not yet** wrapped in
the `[ENT]` / `[ent]` convention — i.e. hardcoded strings that carry an organisation-level meaning.

| Value | Kind | Refs | Locations |
|---|---|:---:|---|
| `vega-star` | GitHub org / author | **2** | `.github/workflows/create-repo.yml:3`, `.github/workflows/destroy-repo.yml:3` |
| `devops-team` | GitHub team slug (CODEOWNERS) | **2** | `src/main.tf:27` (×2 within same `content` string) |
| `sandbox-approvers` | GitHub team slug (HML reviewers) | **1** | `src/terraform.tfvars:11` |
| `sandbox-change-enablers` | GitHub team slug (PRD reviewers) | **1** | `src/terraform.tfvars:12` |
| `us-east-1` | AWS region | **2** | `src/variables.tf:117` (default), `src/terraform.tfvars:7` |
| `reusable-callers` | Callers repository name | **2** | `src/variables.tf:43` (default), `src/terraform.tfvars:9` |

**Total unhighlighted references: 10**

### Fields already using `[ENT]` / `[ent]`

These are correctly marked and will be visible as replacement targets:

| Placeholder | Locations |
|---|---|
| `[ENT]-Sandbox` | `create-repo.yml` (choice input), `terraform.tfvars` (`github_owner`) |
| `[ENT]-Core` | `create-repo.yml` (choice input + step), `destroy-repo.yml` (choice input + step), `terraform.tfvars` (`callers_repo_owner`), `variables.tf` (default `callers_repo_owner`) |
| `[ENT]-Actions` | `create-repo.yml` (choice input), `destroy-repo.yml` (choice input) |
| `[ent]-java-api` | `create-repo.yml` (`repository_name` description), `destroy-repo.yml` (`repository_name` description) |

---

## Required secrets

| Secret | Purpose |
|---|---|
| `GH_APP_ID` | GitHub App client-id |
| `GH_APP_PRIVATE_KEY` | GitHub App private-key PEM |
| `AWS_ROLE_ARN` | IAM role assumed via OIDC to access the S3 state backend |

---

## Required variables (repo-level)

| Variable | Default | Notes |
|---|---|---|
| `TF_VERSION` | `1.3.9` | Terraform CLI version to install |
| `TF_STATE_BUCKET` | — | S3 bucket that holds all Terraform state files |
| `TF_STATE_REGION` | — | AWS region of the S3 bucket and DynamoDB table |
| `TF_STATE_LOCK_TABLE` | — | DynamoDB table used for state locking (`LockID` partition key) |

### State backend layout

```
s3://<TF_STATE_BUCKET>/
  manage-repos/
    [ENT]-Sandbox/
      my-java-api/terraform.tfstate
      my-dotnet-api/terraform.tfstate
    [ENT]-Core/
      shared-lib/terraform.tfstate
    [ENT]-Actions/
      runner-images/terraform.tfstate
```

Each `organization + repository_name` pair gets its own isolated state key.  
Concurrent runs for different repos never contend on the same key or lock.

### IAM role trust policy (OIDC)

The role referenced by `AWS_ROLE_ARN` must trust the GitHub OIDC provider and grant the following S3/DynamoDB permissions scoped to the state bucket:

```json
{
  "Effect": "Allow",
  "Action": [
    "s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket",
    "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"
  ],
  "Resource": [
    "arn:aws:s3:::<TF_STATE_BUCKET>",
    "arn:aws:s3:::<TF_STATE_BUCKET>/*",
    "arn:aws:dynamodb:<region>:<account>:table/<TF_STATE_LOCK_TABLE>"
  ]
}
```

### Scalability model

The same root module and both workflows support any number of organisations and repositories without code changes:

- **Multi-org**: each `workflow_dispatch` run targets exactly one org via the `organization` input. Org is part of the S3 key, so states never collide even if two orgs share a repo name.
- **Multi-repo batch**: trigger `create-repo.yml` multiple times in parallel from a wrapper workflow (using a `matrix` strategy or fan-out calls). The `concurrency` key is scoped to `github.ref_name`, which serialises runs on the same branch but allows parallel runs across branches or from different callers.
- **Multi-team ownership**: CODEOWNERS and environment reviewers are driven by `reviewers_sandbox_approvers` / `reviewers_sandbox_change_enablers` variables, overrideable per run via `TF_VAR_*`.

---

## Inputs (`workflow_dispatch`)

### create-repo.yml

| Input | Required | Description |
|---|---|---|
| `organization` | yes | Target GitHub organisation (choice: `[ENT]-Sandbox`, `[ENT]-Core`, `[ENT]-Actions`) |
| `repository_name` | yes | Name for the new repository |
| `language` | yes | `dotnet` · `node` · `java` · `python` |
| `language_version` | yes | e.g. `21`, `8.0`, `20`, `3.12` |

### destroy-repo.yml

| Input | Required | Description |
|---|---|---|
| `organization` | yes | Organisation that owns the repository to destroy |
| `repository_name` | yes | Name of the repository to destroy |
