# ── ARC controller ────────────────────────────────────────────────────────────
resource "helm_release" "arc_controller" {
  name             = "arc"
  namespace        = var.arc_namespace
  create_namespace = true
  chart            = var.controller_chart
  wait             = true
  wait_for_jobs    = true
  timeout          = var.controller_timeout
}

# ── Runner scale sets (one helm_release per pool) ────────────────────────────
resource "helm_release" "arc_runner_set" {
  for_each         = var.runner_pools
  name             = each.key
  namespace        = each.value.namespace
  create_namespace = true
  chart            = var.runner_chart
  wait             = true
  timeout          = var.runner_timeout
  depends_on       = [helm_release.arc_controller]

  values = [
    templatefile("${path.module}/values/runner-set.yaml.tpl", {
      github_config_url     = each.value.github_config_url != "" ? each.value.github_config_url : var.github_config_url
      runner_group          = each.value.runner_group
      runner_scale_set_name = each.value.runner_scale_set_name
      min_runners           = each.value.min_runners
      max_runners           = each.value.max_runners
      container_mode        = each.value.container_mode
      runner_image          = each.value.runner_image
    })
  ]

  # PAT authentication
  dynamic "set_sensitive" {
    for_each = var.auth_type == "pat" ? [1] : []
    content {
      name  = "githubConfigSecret.github_token"
      value = var.github_token
    }
  }

  # GitHub App authentication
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
