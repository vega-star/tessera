output "arc_controller_namespace" {
  value       = var.arc_namespace
  description = "Namespace where the ARC scale-set controller is deployed."
}

output "runner_pools" {
  value = {
    for name, pool in var.runner_pools : name => {
      namespace             = pool.namespace
      runner_scale_set_name = pool.runner_scale_set_name
      runs_on_label         = pool.runner_scale_set_name
    }
  }
  description = "Deployed runner pools. Use runs_on_label value in workflow runs-on."
}

output "auth_type" {
  value       = var.auth_type
  description = "Authentication type in use: 'pat' or 'app'."
}
