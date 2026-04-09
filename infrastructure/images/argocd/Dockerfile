FROM quay.io/argoproj/argocd:latest

ARG KUBECTL_VERSION=v1.30.2
ARG ARGOCD_MANIFESTS_URL=https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

USER root

# Install curl and kubectl — curl is needed for downloads and for the
# healthcheck; kubectl is used to install ArgoCD into the cluster and to
# maintain the port-forward that exposes the UI.
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl" \
         -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl

# Bundle the ArgoCD install manifests (stable release) so that the
# entrypoint can apply them without a runtime internet dependency.
RUN curl -fsSL "${ARGOCD_MANIFESTS_URL}" -o /argocd-install.yaml

COPY --chmod=0755 infrastructure/images/argocd/docker-entrypoint.sh /docker-entrypoint.sh

# Expose the port-forwarded ArgoCD HTTPS endpoint
EXPOSE 8080

# Health check against the ArgoCD liveness endpoint (HTTP — insecure mode)
HEALTHCHECK --interval=30s --timeout=10s --start-period=90s --retries=5 \
  CMD curl -sf4 http://localhost:8080/healthz | grep -q 'ok' || exit 1

ENTRYPOINT ["/docker-entrypoint.sh"]
