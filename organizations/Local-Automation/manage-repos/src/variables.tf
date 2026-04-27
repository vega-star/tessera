variable "github_token" {
  description = "GitHub Personal Access Token. Não necessário quando autenticando via GitHub App."
  type        = string
  sensitive   = true
  default     = ""
}

variable "callers_repo_token" {
  description = "Token para acessar o repositório de caller workflows (pode ser de outra org). Usa github_token como fallback."
  type        = string
  sensitive   = true
  default     = ""
}

variable "github_app_id" {
  description = "GitHub App ID para autenticação. Usar junto com github_app_installation_id e github_app_pem_file."
  type        = string
  default     = ""
}

variable "github_app_installation_id" {
  description = "GitHub App Installation ID para autenticação."
  type        = string
  default     = ""
}

variable "github_app_pem_file" {
  description = "Conteúdo da chave privada PEM do GitHub App para autenticação."
  type        = string
  sensitive   = true
  default     = ""
}

variable "callers_repo_owner" {
  description = "GitHub org/owner do repositório que contém os caller workflows"
  type        = string
  default     = "[ENT]-Core"
}

variable "callers_repo_name" {
  description = "Nome do repositório que contém os caller workflows"
  type        = string
  default     = "reusable-callers"
}

variable "callers_repo_branch" {
  description = "Branch do repositório de callers de onde os workflows serão lidos"
  type        = string
  default     = "main"
}

variable "caller_workflow_files" {
  description = "Lista de arquivos .yml a copiar de .github/workflows/ do repositório de callers"
  type        = list(string)
  default     = ["deploy-dev.yml", "deploy-release.yml"]
}
variable "github_owner" {
  description = "GitHub organization or user that owns the repository"
  type        = string
}

variable "repository_name" {
  description = "Name of the GitHub repository to create"
  type        = string
}

variable "repository_description" {
  description = "Description of the GitHub repository"
  type        = string
  default     = ""
}

variable "repository_visibility" {
  description = "Visibility of the repository: public or private"
  type        = string
  default     = "private"

  validation {
    condition     = contains(["public", "private", "internal"], var.repository_visibility)
    error_message = "repository_visibility must be one of: public, private, internal."
  }
}

variable "reviewers_sandbox_approvers" {
  description = "GitHub team slug for sandbox approvers. Deixe vazio para criar HML sem reviewers."
  type        = string
  default     = ""
}

variable "reviewers_sandbox_change_enablers" {
  description = "GitHub team slug for sandbox change enablers. Deixe vazio para criar PRD sem reviewers."
  type        = string
  default     = ""
}

variable "default_branch" {
  description = "Default branch name for the repository"
  type        = string
  default     = "main"
}

variable "language" {
  description = "Programming language used in the service (e.g. java, dotnet)"
  type        = string
  default     = ""
}

variable "language_version" {
  description = "Version of the programming language (e.g. 21 for Java, 8.0 for .NET)"
  type        = string
  default     = ""
}

variable "aws_region" {
  description = "AWS region used for deployments (e.g. us-east-1)"
  type        = string
  default     = "us-east-1"
}
