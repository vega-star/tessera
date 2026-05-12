output "arc_controller_namespace" {
  value       = var.arc_namespace
  description = "Namespace where the ARC scale-set controller is deployed."
}

output "arc_runners_namespace" {
  value       = var.runners_namespace
  description = "Namespace where runner pods are created."
}

output "runner_scale_set_name" {
  value       = var.runner_scale_set_name
  description = "Value to use in runs-on to target this runner set."
}

output "auth_type" {
  value       = var.auth_type
  description = "Authentication type in use: 'pat' or 'app'."
}
