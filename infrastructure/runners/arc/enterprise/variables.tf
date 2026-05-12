variable "kubeconfig_path" {
  description = "Path to the kubeconfig file for the target cluster. Defaults to the standard location."
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "kubectl context to use. Leave empty to use the current context."
  type        = string
  default     = ""
}

variable "arc_version" {
  description = "Helm chart version for gha-runner-scale-set-controller and gha-runner-scale-set."
  type        = string
  default     = "0.9.3"
}

variable "arc_namespace" {
  description = "Kubernetes namespace for the ARC controller."
  type        = string
  default     = "arc-systems"
}

variable "runners_namespace" {
  description = "Kubernetes namespace for the runner scale sets."
  type        = string
  default     = "arc-runners"
}

variable "runner_scale_set_name" {
  description = "Label used in runs-on to target this runner set."
  type        = string
  default     = "panoptes-arc"
}

variable "runner_image" {
  description = "Container image for runner pods."
  type        = string
  default     = "ghcr.io/actions/runner:latest"
}

variable "container_mode" {
  description = "Docker-access mode for runner pods: 'dind' (sidecar), 'kubernetes' (ephemeral pods), or '' (host socket)."
  type        = string
  default     = "dind"
}

variable "min_runners" {
  description = "Minimum number of idle runners."
  type        = number
  default     = 1
}

variable "max_runners" {
  description = "Maximum number of concurrent runners."
  type        = number
  default     = 10
}

variable "github_config_url" {
  description = "GitHub repository or organisation URL to register runners against."
  type        = string
}

# ── Authentication — choose one block ────────────────────────────────────────
# PAT authentication (simpler, suitable for repository-scoped runners)
variable "github_token" {
  description = "GitHub PAT. Required when auth_type is 'pat'. Supply via TF_VAR_github_token."
  type        = string
  sensitive   = true
  default     = ""
}

# GitHub App authentication (recommended for organisation-scoped runners)
variable "auth_type" {
  description = "Authentication type: 'pat' or 'app'."
  type        = string
  default     = "pat"

  validation {
    condition     = contains(["pat", "app"], var.auth_type)
    error_message = "auth_type must be 'pat' or 'app'."
  }
}

variable "github_app_id" {
  description = "GitHub App ID. Required when auth_type is 'app'. Supply via TF_VAR_github_app_id."
  type        = string
  sensitive   = false
  default     = ""
}

variable "github_app_installation_id" {
  description = "GitHub App installation ID. Required when auth_type is 'app'. Supply via TF_VAR_github_app_installation_id."
  type        = string
  sensitive   = false
  default     = ""
}

variable "github_app_private_key" {
  description = "PEM-encoded GitHub App private key. Required when auth_type is 'app'. Supply via TF_VAR_github_app_private_key."
  type        = string
  sensitive   = true
  default     = ""
}
