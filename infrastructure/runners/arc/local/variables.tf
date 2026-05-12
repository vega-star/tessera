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

variable "runners_namespace" {
  description = "Kubernetes namespace for the runner scale sets."
  type        = string
  default     = "arc-runners"
}

variable "runner_scale_set_name" {
  description = "Label used in runs-on to target this runner set."
  type        = string
  default     = "panoptes-arc-local"
}

variable "runner_image" {
  description = "Container image for runner pods. Defaults to the official ARC runner; swap in panoptes/general-runner:1.0 for CI tool parity."
  type        = string
  default     = "ghcr.io/actions/runner:latest"
}

variable "container_mode" {
  description = "Docker-access mode for runner pods: 'dind' (sidecar, works in kind), 'kubernetes' (ephemeral pods), or '' (host socket, requires explicit mount)."
  type        = string
  default     = "dind"
}

variable "min_runners" {
  description = "Minimum number of idle runners."
  type        = number
  default     = 0
}

variable "max_runners" {
  description = "Maximum number of concurrent runners."
  type        = number
  default     = 5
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
