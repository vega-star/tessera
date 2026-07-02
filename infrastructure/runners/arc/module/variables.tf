variable "arc_namespace" {
  description = "Kubernetes namespace for the ARC controller."
  type        = string
}

variable "controller_chart" {
  description = "Path to the gha-runner-scale-set-controller chart tarball."
  type        = string
}

variable "runner_chart" {
  description = "Path to the gha-runner-scale-set chart tarball."
  type        = string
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
    Map key = Helm release name.
    Each pool is an independent scale set on GitHub — target with runs-on: <runner_scale_set_name>.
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
}

variable "github_config_url" {
  description = "GitHub repository or organisation URL to register runners against."
  type        = string
}

variable "auth_type" {
  description = "Authentication type: 'pat' or 'app'."
  type        = string
  default     = "pat"

  validation {
    condition     = contains(["pat", "app"], var.auth_type)
    error_message = "auth_type must be 'pat' or 'app'."
  }
}

variable "github_token" {
  description = "GitHub PAT. Required when auth_type is 'pat'. Supply via TF_VAR_github_token."
  type        = string
  sensitive   = true
  default     = ""
}

variable "github_app_id" {
  description = "GitHub App ID. Required when auth_type is 'app'. Supply via TF_VAR_github_app_id."
  type        = string
  default     = ""
}

variable "github_app_installation_id" {
  description = "GitHub App installation ID. Required when auth_type is 'app'."
  type        = string
  default     = ""
}

variable "github_app_private_key" {
  description = "PEM-encoded GitHub App private key. Required when auth_type is 'app'. Supply via TF_VAR_github_app_private_key."
  type        = string
  sensitive   = true
  default     = ""
}
