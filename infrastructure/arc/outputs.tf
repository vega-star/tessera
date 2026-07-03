output "arc_controller_namespace" {
  value       = module.arc.arc_controller_namespace
  description = "Namespace where the ARC scale-set controller is deployed."
}

output "runner_pools" {
  value       = module.arc.runner_pools
  description = "Deployed runner pools. Use runs_on_label value in workflow runs-on."
}

output "auth_type" {
  value       = module.arc.auth_type
  description = "Authentication type in use: 'pat' or 'app'."
}

output "kube_context" {
  value       = local.kube_context
  description = "kubectl context used for this deployment."
}
