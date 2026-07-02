variable "kubeconfig_path" {
  description = "Path to the kubeconfig file for the target cluster."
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

variable "controller_timeout" {
  description = "Helm install timeout in seconds for the ARC controller."
  type        = number
  default     = 300
}

variable "runner_timeout" {
  description = "Helm install timeout in seconds for each runner scale set."
  type        = number
  default     = 300
}

variable "runner_pools" {
  description = <<-EOT
    Runner scale sets to deploy under this ARC controller.
    Map key   = Helm release name.
    Each pool is an independent scale set on GitHub — target with runs-on: <runner_scale_set_name>.
    Multiple pools share one controller but can use different images, limits, or GitHub targets.
  EOT
  type = map(object({
    namespace             = optional(string, "arc-runners")
    runner_scale_set_name = string
    github_config_url     = optional(string, "")
    runner_group          = optional(string, "")
    runner_image          = optional(string, "ghcr.io/actions/runner:latest")
    container_mode        = optional(string, "dind")
    min_runners           = optional(number, 1)
    max_runners           = optional(number, 10)
  }))
  default = {
    "arc-runner-set" = {
      runner_scale_set_name = "panoptes-arc"
    }
  }
}

variable "github_config_url" {
  description = "GitHub repository or organisation URL to register runners against (e.g. https://github.com/vega-star/panoptes)."
  type        = string
}

# ── Authentication — choose one block ────────────────────────────────────────

variable "auth_type" {
  description = "Authentication type: 'pat' or 'app'."
  type        = string
  default     = "pat"

  validation {
    condition     = contains(["pat", "app"], var.auth_type)
    error_message = "auth_type must be 'pat' or 'app'."
  }
}

# PAT authentication (simpler, suitable for repository-scoped runners)
variable "github_token" {
  description = "GitHub PAT. Required when auth_type is 'pat'. Supply via TF_VAR_github_token."
  type        = string
  sensitive   = true
  default     = ""
}

# GitHub App authentication (recommended for organisation-scoped runners)
variable "github_app_id" {
  description = "GitHub App ID. Required when auth_type is 'app'. Supply via TF_VAR_github_app_id."
  type        = string
  default     = ""
}

variable "github_app_installation_id" {
  description = "GitHub App installation ID. Required when auth_type is 'app'. Supply via TF_VAR_github_app_installation_id."
  type        = string
  default     = ""
}

variable "github_app_private_key" {
  description = "PEM-encoded GitHub App private key. Required when auth_type is 'app'. Supply via TF_VAR_github_app_private_key."
  type        = string
  sensitive   = true
  default     = ""
}
