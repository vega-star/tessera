data "http" "caller_workflows" {
  for_each = toset(var.caller_workflow_files)

  url = "https://api.github.com/repos/${var.callers_repo_owner}/${var.callers_repo_name}/contents/.github/workflows/${each.key}?ref=${var.callers_repo_branch}"

  request_headers = {
    Authorization = "Bearer ${var.callers_repo_token != "" ? var.callers_repo_token : var.github_token}"
    Accept        = "application/vnd.github.v3.raw"
  }

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "Falha ao buscar workflow '${each.key}' de ${var.callers_repo_owner}/${var.callers_repo_name} (branch: ${var.callers_repo_branch}). Status: ${self.status_code}. Verifique se o repositório existe e se o token tem acesso."
    }
  }
}

resource "github_repository_file" "workflows" {
  for_each            = data.http.caller_workflows
  repository          = github_repository.this.name
  branch              = var.default_branch
  file                = ".github/workflows/${each.key}"
  content             = each.value.response_body
  commit_message      = "chore: add CI/CD workflow callers [skip ci]"
  overwrite_on_create = true

  depends_on = [github_repository.this]
}
