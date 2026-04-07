# Custom kind node image for local cluster experiments.
# Base image must remain a valid kind node image.
FROM kindest/node:v1.30.0

USER root

# Lightweight tools to emulate a cloud-ops flavored node baseline.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       curl \
       jq \
       iproute2 \
       iputils-ping \
       netcat-openbsd \
       dnsutils \
    && rm -rf /var/lib/apt/lists/*

LABEL org.opencontainers.image.title="panoptes-kind-node"
LABEL org.opencontainers.image.description="Custom kind node image for local EKS-like experiments"
