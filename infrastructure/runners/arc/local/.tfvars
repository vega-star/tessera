cluster_name      = "panoptes-local"
kubeconfig_path   = "../../../clusters/local/.kube/config"
arc_version       = "0.9.3"
arc_namespace     = "arc-systems"
github_config_url = "https://github.com/vega-star/panoptes"
# github_token is intentionally absent — supply via: export TF_VAR_github_token=<token>

# Runner pools — each entry becomes one Helm release (one scale set on GitHub).
# Add more entries to support e.g. builds vs deploys with different images.
runner_pools = {
  "arc-runner-set" = {
    namespace             = "arc-runners"
    runner_scale_set_name = "panoptes-arc-local"
    runner_image          = "ghcr.io/actions/runner:latest"
    container_mode        = "dind"
    min_runners           = 0
    max_runners           = 5
  }
}
