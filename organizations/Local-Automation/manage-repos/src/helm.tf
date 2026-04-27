resource "github_repository_file" "helm_chart" {
  repository = github_repository.this.name
  branch     = var.default_branch
  file       = "helm/chart.yaml"
  content = templatefile("${path.module}/templates/chart.yaml", {
    app_name        = var.repository_name
    app_description = var.repository_description != "" ? var.repository_description : var.repository_name
  })
  commit_message      = "chore: add helm chart [skip ci]"
  overwrite_on_create = true

  depends_on = [github_repository.this]
}

resource "github_repository_file" "helm_deployment" {
  repository = github_repository.this.name
  branch     = var.default_branch
  file       = "helm/templates/deployment.yaml"
  content = templatefile("${path.module}/templates/deployment.yaml", {
    app_name = var.repository_name
    language = var.language
    app_port = var.language == "dotnet" ? 80 : 8080
  })
  commit_message      = "chore: add helm deployment template [skip ci]"
  overwrite_on_create = true

  depends_on = [github_repository.this]
}

resource "github_repository_file" "helm_values" {
  for_each = {
    "config/values-DEV.yaml" = "DEV"
    "config/values-HML.yaml" = "HML"
    "config/values-PRD.yaml" = "PRD"
  }

  repository          = github_repository.this.name
  branch              = var.default_branch
  file                = each.key
  content             = "# Helm values for ${each.value} environment\n"
  commit_message      = "chore: add helm values for ${each.value} [skip ci]"
  overwrite_on_create = true

  depends_on = [github_repository.this]
}
