locals {
  kubeconfig_path  = abspath(pathexpand(var.kubeconfig_path))
  kube_context     = var.kube_context != "" ? var.kube_context : null
  controller_chart = "${path.module}/charts/gha-runner-scale-set-controller-${var.arc_version}.tgz"
  runner_chart     = "${path.module}/charts/gha-runner-scale-set-${var.arc_version}.tgz"
}

provider "helm" {
  kubernetes {
    config_path    = local.kubeconfig_path
    config_context = local.kube_context
  }
}

module "arc" {
  source = "./module"

  arc_namespace              = var.arc_namespace
  controller_chart           = local.controller_chart
  runner_chart               = local.runner_chart
  controller_timeout         = var.controller_timeout
  runner_timeout             = var.runner_timeout
  runner_pools               = var.runner_pools
  github_config_url          = var.github_config_url
  auth_type                  = var.auth_type
  github_token               = var.github_token
  github_app_id              = var.github_app_id
  github_app_installation_id = var.github_app_installation_id
  github_app_private_key     = var.github_app_private_key
}
