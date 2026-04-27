# Branch rulesets applied to every provisioned repository.
# Each resource here mirrors a JSON reference file in policies/.
# To add a new ruleset: save the exported GitHub JSON to policies/<name>.json
# and add a corresponding resource block below.

# Policy source: policies/branch_push_protection.json
resource "github_repository_ruleset" "branch_push_protection" {
  repository  = github_repository.this.name
  name        = "Branch Push Protection"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      exclude = []
      include = ["~DEFAULT_BRANCH", "refs/heads/release/**/*"]
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count   = 1
      dismiss_stale_reviews_on_push     = true
      require_code_owner_review         = true
      require_last_push_approval        = true
      required_review_thread_resolution = false
    }

    required_code_scanning {
      required_code_scanning_tool {
        tool                      = "CodeQL"
        security_alerts_threshold = "high_or_higher"
        alerts_threshold          = "errors"
      }
    }
  }

  # Must be activated after all files are committed so the PR-required and
  # code-scanning rules do not block Terraform's own direct pushes.
  depends_on = [
    github_repository_file.codeowners,
    github_repository_file.workflows,
    github_repository_file.helm_chart,
    github_repository_file.helm_deployment,
    github_repository_file.helm_values,
  ]
}
