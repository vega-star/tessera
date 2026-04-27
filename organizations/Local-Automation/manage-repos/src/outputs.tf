output "repository_url" {
  description = "URL of the created GitHub repository"
  value       = github_repository.this.html_url
}

output "repository_full_name" {
  description = "Full name (owner/repo) of the created repository"
  value       = github_repository.this.full_name
}

output "repository_ssh_clone_url" {
  description = "SSH URL to clone the repository"
  value       = github_repository.this.ssh_clone_url
}

output "workflow_files" {
  description = "Paths of the workflow files created inside the repository"
  value       = [for k in keys(github_repository_file.workflows) : ".github/workflows/${k}"]
}
