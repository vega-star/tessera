resource "github_repository" "this" {
  name        = var.repository_name
  description = var.repository_description
  visibility  = var.repository_visibility

  # auto_init cria o primeiro commit (README) para que o branch padrão exista
  # antes de os arquivos de workflow serem adicionados.
  auto_init = true

  lifecycle {
    # Imutável após criação — para novo repositório use ./create-repo.sh com outro nome.
    ignore_changes = all
  }
}

resource "github_branch_default" "this" {
  repository = github_repository.this.name
  branch     = var.default_branch

  depends_on = [github_repository_file.workflows]
}

resource "github_repository_file" "codeowners" {
  repository          = github_repository.this.name
  branch              = var.default_branch
  file                = ".github/CODEOWNERS"
  content             = ".github/** @${var.github_owner}/devops-team\n /helm/** @${var.github_owner}/devops-team"
  commit_message      = "chore: add CODEOWNERS [skip ci]"
  overwrite_on_create = true

  # Must be added after all other files so CODEOWNERS protection does not
  # block Terraform's direct pushes to .github/** and helm/**.
  depends_on = [
    github_repository_file.workflows,
    github_repository_file.helm_chart,
    github_repository_file.helm_deployment,
    github_repository_file.helm_values,
  ]
}
