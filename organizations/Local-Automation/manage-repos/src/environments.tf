data "github_team" "sandbox_approvers" {
  count = var.reviewers_sandbox_approvers != "" ? 1 : 0
  slug  = var.reviewers_sandbox_approvers
}

data "github_team" "sandbox_change_enablers" {
  count = var.reviewers_sandbox_change_enablers != "" ? 1 : 0
  slug  = var.reviewers_sandbox_change_enablers
}

resource "github_team_repository" "sandbox_approvers" {
  count      = var.reviewers_sandbox_approvers != "" ? 1 : 0
  team_id    = data.github_team.sandbox_approvers[0].id
  repository = github_repository.this.name
  permission = "pull"

  depends_on = [github_repository.this]
}

resource "github_team_repository" "sandbox_change_enablers" {
  count      = var.reviewers_sandbox_change_enablers != "" ? 1 : 0
  team_id    = data.github_team.sandbox_change_enablers[0].id
  repository = github_repository.this.name
  permission = "pull"

  depends_on = [github_repository.this]
}

resource "github_repository_environment" "DEV" {
  repository          = github_repository.this.name
  environment         = "DEV"
  prevent_self_review = false
  depends_on          = [github_repository.this]
}

resource "github_repository_environment" "HML" {
  repository          = github_repository.this.name
  environment         = "HML"
  prevent_self_review = var.reviewers_sandbox_approvers != ""

  dynamic "reviewers" {
    for_each = var.reviewers_sandbox_approvers != "" ? [1] : []
    content {
      teams = [tonumber(data.github_team.sandbox_approvers[0].id)]
    }
  }

  depends_on = [github_team_repository.sandbox_approvers]
}

resource "github_repository_environment" "PRD" {
  repository          = github_repository.this.name
  environment         = "PRD"
  prevent_self_review = var.reviewers_sandbox_change_enablers != ""

  dynamic "reviewers" {
    for_each = var.reviewers_sandbox_change_enablers != "" ? [1] : []
    content {
      teams = [tonumber(data.github_team.sandbox_change_enablers[0].id)]
    }
  }

  depends_on = [github_team_repository.sandbox_change_enablers]
}
