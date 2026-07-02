locals {
  kube_context    = "kind-${var.cluster_name}"
  kubeconfig_path = abspath(pathexpand(var.kubeconfig_path))
  kind_config_path = "/tmp/panoptes-kind-${var.cluster_name}.yaml"
  cluster_image_dockerfile = abspath(var.cluster_image_dockerfile)
  cluster_image_context    = abspath(var.cluster_image_context)
  image_ref       = "${var.image_repository}:${var.image_tag}"
}

resource "null_resource" "kind_node_image" {
  triggers = {
    enabled        = tostring(var.cluster_image_build_enabled)
    kind_node_image = var.kind_node_image
    dockerfile_path = local.cluster_image_dockerfile
    context_path    = local.cluster_image_context
    dockerfile_sha  = fileexists(local.cluster_image_dockerfile) ? filesha256(local.cluster_image_dockerfile) : "missing"
  }

  provisioner "local-exec" {
    command = <<-EOT
      set -euo pipefail
      if [ "${var.cluster_image_build_enabled}" != "true" ]; then
        echo "Custom kind node image build disabled. Using ${var.kind_node_image}."
        exit 0
      fi

      if [ ! -f "${local.cluster_image_dockerfile}" ]; then
        echo "Cluster image Dockerfile not found: ${local.cluster_image_dockerfile}" >&2
        exit 1
      fi

      if [ ! -d "${local.cluster_image_context}" ]; then
        echo "Cluster image context not found: ${local.cluster_image_context}" >&2
        exit 1
      fi

      docker build --pull=false -t "${var.kind_node_image}" -f "${local.cluster_image_dockerfile}" "${local.cluster_image_context}"
    EOT
    interpreter = ["/bin/bash", "-c"]
  }
}

resource "null_resource" "kind_cluster" {
  triggers = {
    cluster_name = var.cluster_name
    host_port    = tostring(var.host_port)
    node_port    = tostring(var.node_port)
  }

  depends_on = [null_resource.kind_node_image]

  provisioner "local-exec" {
    command = <<-EOT
      set -euo pipefail
      export KUBECONFIG="${local.kubeconfig_path}"
      mkdir -p "$(dirname "$KUBECONFIG")"

      cat > "${local.kind_config_path}" <<EOF
      kind: Cluster
      apiVersion: kind.x-k8s.io/v1alpha4
      nodes:
        - role: control-plane
          image: ${var.kind_node_image}
          extraPortMappings:
            - containerPort: ${var.node_port}
              hostPort: ${var.host_port}
              protocol: TCP
      EOF

      if ! kind get clusters | grep -Fxq "${var.cluster_name}"; then
        kind create cluster --name "${var.cluster_name}" --config "${local.kind_config_path}"
      fi

      kind export kubeconfig --name "${var.cluster_name}" --kubeconfig "$KUBECONFIG"
      kubectl --context "${local.kube_context}" get nodes >/dev/null
    EOT
    interpreter = ["/bin/bash", "-c"]
  }

  provisioner "local-exec" {
    command = <<-EOT
      set -euo pipefail
      for node in $(kind get nodes --name "${var.cluster_name}" 2>/dev/null); do
        docker update --restart=unless-stopped "$node"
        echo "Set restart policy on $node"
      done
    EOT
    interpreter = ["/bin/bash", "-c"]
  }
}

resource "null_resource" "kind_load_image" {
  triggers = {
    cluster_name = var.cluster_name
    image_ref    = local.image_ref
  }

  depends_on = [null_resource.kind_cluster]

  provisioner "local-exec" {
    command = <<-EOT
      set -euo pipefail
      export KUBECONFIG="${local.kubeconfig_path}"
      mkdir -p "$(dirname "$KUBECONFIG")"

      cat > "${local.kind_config_path}" <<EOF
      kind: Cluster
      apiVersion: kind.x-k8s.io/v1alpha4
      nodes:
        - role: control-plane
          image: ${var.kind_node_image}
          extraPortMappings:
            - containerPort: ${var.node_port}
              hostPort: ${var.host_port}
              protocol: TCP
      EOF

      if ! kind get clusters | grep -Fxq "${var.cluster_name}"; then
        kind create cluster --name "${var.cluster_name}" --config "${local.kind_config_path}"
      fi

      kind export kubeconfig --name "${var.cluster_name}" --kubeconfig "$KUBECONFIG"

      if ! docker image inspect "${local.image_ref}" >/dev/null 2>&1; then
        TMP_DIR=$(mktemp -d)
        if docker image inspect 'node:16-buster-slim' >/dev/null 2>&1; then
          BASE_IMAGE='node:16-buster-slim'
          printf '%s\n' \
            "FROM $${BASE_IMAGE}" \
            'WORKDIR /app' \
            'COPY index.html /app/index.html' \
            'COPY server.js /app/server.js' \
            'EXPOSE 80' \
            'CMD ["node", "/app/server.js"]' \
            > "$TMP_DIR/Dockerfile"
          printf '%s\n' \
            'const http = require("http");' \
            'const fs = require("fs");' \
            'const body = fs.readFileSync("/app/index.html");' \
            'http.createServer((req, res) => {' \
            '  res.writeHead(200, {"Content-Type": "text/html; charset=utf-8"});' \
            '  res.end(body);' \
            '}).listen(80, "0.0.0.0");' \
            > "$TMP_DIR/server.js"
        elif docker image inspect 'mirror.gcr.io/node:16-buster-slim' >/dev/null 2>&1; then
          BASE_IMAGE='mirror.gcr.io/node:16-buster-slim'
          printf '%s\n' \
            "FROM $${BASE_IMAGE}" \
            'WORKDIR /app' \
            'COPY index.html /app/index.html' \
            'COPY server.js /app/server.js' \
            'EXPOSE 80' \
            'CMD ["node", "/app/server.js"]' \
            > "$TMP_DIR/Dockerfile"
          printf '%s\n' \
            'const http = require("http");' \
            'const fs = require("fs");' \
            'const body = fs.readFileSync("/app/index.html");' \
            'http.createServer((req, res) => {' \
            '  res.writeHead(200, {"Content-Type": "text/html; charset=utf-8"});' \
            '  res.end(body);' \
            '}).listen(80, "0.0.0.0");' \
            > "$TMP_DIR/server.js"
        elif docker image inspect 'panoptes/general-runner:1.0' >/dev/null 2>&1; then
          BASE_IMAGE='panoptes/general-runner:1.0'
          printf '%s\n' \
            "FROM $${BASE_IMAGE}" \
            'WORKDIR /app' \
            'COPY index.html /app/index.html' \
            'EXPOSE 80' \
            'CMD ["python", "-m", "http.server", "80", "--directory", "/app"]' \
            > "$TMP_DIR/Dockerfile"
        else
          echo 'No suitable local base image found for fallback image build.' >&2
          echo 'Build or tag the target image locally before running make apply.' >&2
          exit 1
        fi

        printf '%s\n' \
          '<html>' \
          '<head><title>Panoptes Local Backend</title></head>' \
          '<body>' \
          '  <h1>Panoptes Local Backend</h1>' \
          '  <p>Fallback image built automatically because ${local.image_ref} was not present locally.</p>' \
          '</body>' \
          '</html>' \
          > "$TMP_DIR/index.html"
        docker build --pull=false -t "${local.image_ref}" "$TMP_DIR"
        rm -rf "$TMP_DIR"
      fi

      kind load docker-image "${local.image_ref}" --name "${var.cluster_name}"
    EOT
    interpreter = ["/bin/bash", "-c"]
  }
}

resource "null_resource" "namespace" {
  triggers = {
    cluster_name = var.cluster_name
    namespace    = var.namespace
  }

  depends_on = [null_resource.kind_cluster]

  provisioner "local-exec" {
    command = <<-EOT
      set -euo pipefail
      export KUBECONFIG="${local.kubeconfig_path}"
      mkdir -p "$(dirname "$KUBECONFIG")"
      kind export kubeconfig --name "${var.cluster_name}" --kubeconfig "$KUBECONFIG"
      kubectl --context "${local.kube_context}" create namespace "${var.namespace}" --dry-run=client -o yaml | kubectl --context "${local.kube_context}" apply -f -
    EOT
    interpreter = ["/bin/bash", "-c"]
  }
}

resource "null_resource" "helm_release" {
  triggers = {
    cluster_name     = var.cluster_name
    namespace        = var.namespace
    release_name     = var.release_name
    chart_path       = abspath(var.chart_path)
    project_key      = var.project_key
    image_repository = var.image_repository
    image_tag        = var.image_tag
    node_port        = tostring(var.node_port)
  }

  depends_on = [null_resource.namespace, null_resource.kind_load_image]

  provisioner "local-exec" {
    command = <<-EOT
      set -euo pipefail
      export KUBECONFIG="${local.kubeconfig_path}"
      mkdir -p "$(dirname "$KUBECONFIG")"
      kind export kubeconfig --name "${var.cluster_name}" --kubeconfig "$KUBECONFIG"
      helm upgrade --install "${var.release_name}" "${abspath(var.chart_path)}" \
        --kube-context "${local.kube_context}" \
        --namespace "${var.namespace}" \
        --create-namespace \
        --set nameOverride="${var.project_key}" \
        --set image.repository="${var.image_repository}" \
        --set image.tag="${var.image_tag}" \
        --set service.nodePort="${var.node_port}"

      kubectl --context "${local.kube_context}" -n "${var.namespace}" rollout status deployment/"${var.release_name}" --timeout=180s
    EOT
    interpreter = ["/bin/bash", "-c"]
  }
}
