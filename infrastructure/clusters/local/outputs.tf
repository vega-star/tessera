output "cluster_name" {
  value = var.cluster_name
}

output "kube_context" {
  value = "kind-${var.cluster_name}"
}

output "namespace" {
  value = var.namespace
}

output "release_name" {
  value = var.release_name
}

output "image" {
  value = "${var.image_repository}:${var.image_tag}"
}

output "host_port" {
  value = var.host_port
}

output "node_port" {
  value = var.node_port
}

output "app_url" {
  value = "http://localhost:${var.host_port}"
}
