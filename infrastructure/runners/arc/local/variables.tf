variable "cluster_name" {
  description = "Name of the local kind cluster to deploy ARC onto. Must already exist (created by infrastructure/clusters/local)."
  type        = string
  default     = "panoptes-local"
}

variable "kubeconfig_path" {
  description = "Path to the kubeconfig file exported by the kind cluster."
  type        = string
  default     = "../../../clusters/local/.kube/config"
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
    github_config_url     = optional(string, "") # "" = inherit top-level github_config_url
    runner_image          = optional(string, "ghcr.io/actions/runner:latest")
    container_mode        = optional(string, "dind")
    min_runners           = optional(number, 0)
    max_runners           = optional(number, 5)
  }))
  default = {
    "arc-runner-set" = {
      namespace             = "arc-runners"
      runner_scale_set_name = "panoptes-arc-local"
    }
  }
}

variable "github_config_url" {
  description = "GitHub repository or organisation URL to register runners against (e.g. https://github.com/vega-star/panoptes)."
  type        = string
}

variable "github_token" {
  description = "GitHub PAT with 'repo' scope (repo runner) or 'manage_runners:org' (org runner). Set via TF_VAR_github_token or the secrets store — never commit this value."
  type        = string
  sensitive   = true
}
