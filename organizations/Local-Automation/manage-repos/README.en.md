# manage-repos

**Language:** [Português (Brasil)](README.md) | English

GitHub Actions workflows for creating and managing repositories in a GitHub
organization with Terraform. All Terraform operations authenticate through a
**GitHub App**; personal access tokens are not written to state.

## How it works

```text
workflow_dispatch
  └── create-repo.yml / destroy-repo.yml
        ├── actions/create-github-app-token   (target organization)
        ├── actions/create-github-app-token   ([ENT]-Core — read callers)
        ├── Terraform init / workspace select
        └── Terraform apply / destroy
              ├── github_repository
              ├── github_branch_default
              ├── github_repository_file  (CODEOWNERS, workflows, Helm chart)
              ├── github_repository_environment  (DEV / HML / PRD)
              ├── github_repository_ruleset  (branch protection and CodeQL)
              └── github_actions_variable  (LANGUAGE, LANGUAGE_VERSION, IMAGE_NAME, AWS_REGION)
```

## `[ENT]` placeholder convention

Fields marked `[ENT]` or `[ent]` are enterprise-specific and must be replaced
before deployment to a real organization. The following values are not yet
wrapped in the convention and need review:

| Value | Kind | Refs | Locations |
|---|---|---:|---|
| `vega-star` | GitHub organization / author | **2** | `.github/workflows/create-repo.yml:3`, `.github/workflows/destroy-repo.yml:3` |
| `devops-team` | GitHub team slug (CODEOWNERS) | **2** | `src/main.tf:27` (×2 within the same `content` string) |
| `sandbox-approvers` | GitHub team slug (HML reviewers) | **1** | `src/terraform.tfvars:11` |
| `sandbox-change-enablers` | GitHub team slug (PRD reviewers) | **1** | `src/terraform.tfvars:12` |
| `us-east-1` | AWS region | **2** | `src/variables.tf:117` (default), `src/terraform.tfvars:7` |
| `reusable-callers` | Callers repository name | **2** | `src/variables.tf:43` (default), `src/terraform.tfvars:9` |

**Total unhighlighted references: 10**

### Fields already using `[ENT]` / `[ent]`

| Placeholder | Locations |
|---|---|
| `[ENT]-Sandbox` | `create-repo.yml` (choice input), `terraform.tfvars` (`github_owner`) |
| `[ENT]-Core` | `create-repo.yml` and `destroy-repo.yml` (choice and step), `terraform.tfvars` (`callers_repo_owner`), `variables.tf` (default) |
| `[ENT]-Actions` | `create-repo.yml` and `destroy-repo.yml` (choice input) |
| `[ent]-java-api` | `create-repo.yml` and `destroy-repo.yml` (`repository_name` description) |

Do not invent organization or team values. Confirm them with the responsible
team before replacing placeholders.

## Required secrets

| Secret | Purpose |
|---|---|
| `GH_APP_ID` | GitHub App ID |
| `GH_APP_PRIVATE_KEY` | GitHub App private-key PEM |
| `AWS_ROLE_ARN` | Role assumed through OIDC to access the S3 backend |

## Required repository variables

| Variable | Default | Notes |
|---|---|---|
| `TF_VERSION` | `1.3.9` | Terraform CLI version |
| `TF_STATE_BUCKET` | — | S3 bucket for Terraform state |
| `TF_STATE_REGION` | — | AWS region for the S3 bucket and DynamoDB table |
| `TF_STATE_LOCK_TABLE` | — | DynamoDB lock table (`LockID` partition key) |

### State backend layout

```text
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

Each `organization + repository_name` pair receives an isolated state key.
Concurrent runs for different repositories do not contend for the same key or
lock.

### IAM role trust policy (OIDC)

The role referenced by `AWS_ROLE_ARN` must trust GitHub's OIDC provider and
receive S3/DynamoDB permissions scoped to the state bucket and table:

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

### Scalability

The same module and both workflows support multiple organizations and
repositories:

- **Multiple organizations:** each `workflow_dispatch` run selects one
  organization. The organization is part of the S3 key, preventing collisions.
- **Repository batches:** a wrapper workflow can dispatch multiple runs in
  parallel through a `matrix` or fan-out. The `concurrency` key serializes
  runs on the same branch.
- **Multiple teams:** CODEOWNERS and environment reviewers are driven by
  `reviewers_sandbox_approvers` and `reviewers_sandbox_change_enablers`, which
  can be overridden through `TF_VAR_*`.

## Inputs (`workflow_dispatch`)

### `create-repo.yml`

| Input | Required | Description |
|---|---|---|
| `organization` | Yes | Target organization: `[ENT]-Sandbox`, `[ENT]-Core`, or `[ENT]-Actions` |
| `repository_name` | Yes | Name for the new repository |
| `language` | Yes | `dotnet`, `node`, `java`, or `python` |
| `language_version` | Yes | e.g. `21`, `8.0`, `20`, or `3.12` |

### `destroy-repo.yml`

| Input | Required | Description |
|---|---|---|
| `organization` | Yes | Organization that owns the repository to remove |
| `repository_name` | Yes | Name of the repository to remove |
