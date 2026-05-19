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

# ── ARC controller ────────────────────────────────────────────────────────────
resource "helm_release" "arc_controller" {
  name             = "arc"
  namespace        = var.arc_namespace
  create_namespace = true
  chart            = local.controller_chart
  wait             = true
  wait_for_jobs    = true
  timeout          = 300
}

# ── Runner scale sets (one helm_release per pool) ────────────────────────────
resource "helm_release" "arc_runner_set" {
  for_each         = var.runner_pools
  name             = each.key
  namespace        = each.value.namespace
  create_namespace = true
  chart            = local.runner_chart
  wait             = true
  timeout          = 300
  depends_on       = [helm_release.arc_controller]

  values = [
    yamlencode({
      githubConfigUrl    = each.value.github_config_url != "" ? each.value.github_config_url : var.github_config_url
      runnerScaleSetName = each.value.runner_scale_set_name
      minRunners         = each.value.min_runners
      maxRunners         = each.value.max_runners
      containerMode = {
        type = each.value.container_mode
      }
      template = {
        spec = {
          containers = [{
            name  = "runner"
            image = each.value.runner_image
          }]
        }
      }
    })
  ]

  # PAT auth
  dynamic "set_sensitive" {
    for_each = var.auth_type == "pat" ? [1] : []
    content {
      name  = "githubConfigSecret.github_token"
      value = var.github_token
    }
  }

  # GitHub App auth
  dynamic "set_sensitive" {
    for_each = var.auth_type == "app" ? [1] : []
    content {
      name  = "githubConfigSecret.github_app_private_key"
      value = var.github_app_private_key
    }
  }

  dynamic "set" {
    for_each = var.auth_type == "app" ? [1] : []
    content {
      name  = "githubConfigSecret.github_app_id"
      value = var.github_app_id
    }
  }

  dynamic "set" {
    for_each = var.auth_type == "app" ? [1] : []
    content {
      name  = "githubConfigSecret.github_app_installation_id"
      value = var.github_app_installation_id
    }
  }
}
