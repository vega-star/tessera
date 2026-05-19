# ── Stable org-level defaults ────────────────────────────────────────────────
# Volatile per-run values (repository_name, language, language_version,
# github_owner) are injected at runtime via TF_VAR_* environment variables
# by the GitHub Actions workflows and must NOT be set here.
github_owner           = "[ENT]-Sandbox" # Where the repositories will be created.
repository_visibility  = "private"
aws_region             = "us-east-1"
callers_repo_owner     = "[ENT]-Core" # Where the reusable workflow callers are located. This is expected to be a single repo that all repos in the org pull from.
callers_repo_name      = "reusable-callers"
callers_repo_branch    = "main"
reviewers_sandbox_approvers       = "sandbox-approvers"
reviewers_sandbox_change_enablers = "sandbox-change-enablers"
