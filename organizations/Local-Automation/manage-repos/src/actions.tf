resource "github_actions_variable" "language" {
  repository    = github_repository.this.name
  variable_name = "LANGUAGE"
  value         = var.language

  depends_on = [github_repository.this]
}

resource "github_actions_variable" "language_version" {
  repository    = github_repository.this.name
  variable_name = "LANGUAGE_VERSION"
  value         = var.language_version

  depends_on = [github_repository.this]
}

resource "github_actions_variable" "image_name" {
  repository    = github_repository.this.name
  variable_name = "IMAGE_NAME"
  value         = var.repository_name

  depends_on = [github_repository.this]
}

resource "github_actions_variable" "aws_region" {
  repository    = github_repository.this.name
  variable_name = "AWS_REGION"
  value         = var.aws_region

  depends_on = [github_repository.this]
}
