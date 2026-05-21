# Local mode — ARC on the kind cluster managed by infrastructure/clusters/local.
# Switch to this mode with: make arc-local-apply  (or make arc-apply MODE=local)

auth_type          = "app"
kubeconfig_path    = "../../clusters/local/.kube/config"
kube_context       = "kind-panoptes-local"
arc_version        = "0.9.3"
arc_namespace      = "action-runner-controller"
github_config_url  = "https://github.com/vega-star/panoptes" # Target URL to fetch registration tokens from. Can be either a repo or org URL.
controller_timeout = 600

# Authentication parameters for GitHub App (required when auth_type = "app") are not included here for security reasons.

# Runner pools — each entry becomes one Helm release (one scale set on GitHub).
runner_pools = {
  "arc-runner-set" = {
    namespace             = "arc-runners"
    runner_scale_set_name = "panoptes-arc-local"
    runner_image          = "ghcr.io/actions/actions-runner:latest"
    container_mode        = "dind"
    min_runners           = 0
    max_runners           = 5
  }
}
