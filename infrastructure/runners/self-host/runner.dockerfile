# Self-hosted GitHub Actions runner image.
#
# Includes all CI/CD tools (JDK 21, .NET 8, Python 3, Node 20, Docker CLI,
# Snyk, SonarScanner, OWASP ZAP, Helm, kubectl, kind, Terraform) and the
# GitHub Actions runner agent. Can be used standalone in any project.
#
# The runner binaries are downloaded from GitHub during the build.
#
# Build arguments:
#   RUNNER_VERSION  — runner release to download  (default: 2.334.0)
#   RUNNER_SHA256   — SHA256 of the linux-x64 archive for that version
#                     Update both values together from https://github.com/actions/runner/releases
#
# Required environment variables at runtime:
#   GITHUB_URL    — repository or organisation URL to register against
#   RUNNER_TOKEN  — time-limited registration token from GitHub
#
# Optional environment variables at runtime:
#   RUNNER_NAME   — runner display name (default: self-hosted-runner)
#   RUNNER_LABELS — comma-separated labels (default: self-hosted,linux)

FROM mcr.microsoft.com/dotnet/sdk:8.0-jammy

ENV SONAR_SCANNER_VERSION=6.2.1.4610
ENV ZAP_VERSION=2.17.0
ENV KUBECTL_VERSION=v1.30.2
ENV HELM_VERSION=v3.16.1
ENV KIND_VERSION=v0.24.0
ENV TERRAFORM_VERSION=1.9.8
ENV DEBIAN_FRONTEND=noninteractive

# Install base CI/CD tools and dependencies.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        npm \
        dotnet-sdk-8.0 \
        ca-certificates \
        curl \
        git \
        gh \
        python3 \
        python3-pip \
        python3-venv \
        python-is-python3 \
        openjdk-21-jdk \
        maven \
        docker.io \
        unzip \
        zip \
        xz-utils \
        jq \
    && rm -rf /var/lib/apt/lists/*

# Install yq for YAML processing in CI workflows.
RUN wget https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64 -O /usr/local/bin/yq &&\
    chmod +x /usr/local/bin/yq

# Install Docker to provision containers for testing and deployment actions.
RUN curl -fLo docker.tgz https://download.docker.com/linux/static/stable/x86_64/docker-20.10.8.tgz \
   && tar zxvf docker.tgz \
   && mv docker/* /usr/bin/ \
   && rm -rf docker.tgz

# Install Snyk CLI globally for security scanning.
RUN npm install -g snyk

# Install Node for JavaScript actions.
RUN curl -fsSL https://nodejs.org/dist/v20.19.0/node-v20.19.0-linux-x64.tar.xz \
    | tar -xJ -C /usr/local --strip-components=1

# Install Kubernetes tooling (kubectl, helm, kind).
RUN curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl" -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl \
    && curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" -o /tmp/helm.tar.gz \
    && tar -xzf /tmp/helm.tar.gz -C /tmp \
    && mv /tmp/linux-amd64/helm /usr/local/bin/helm \
    && chmod +x /usr/local/bin/helm \
    && rm -rf /tmp/helm.tar.gz /tmp/linux-amd64 \
    && curl -fsSL "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64" -o /usr/local/bin/kind \
    && chmod +x /usr/local/bin/kind

# Install sonar-scanner CLI for code quality analysis.
RUN curl -sSL "https://binaries.sonarsource.com/Distribution/sonar-scanner-cli/sonar-scanner-cli-${SONAR_SCANNER_VERSION}-linux-x64.zip" -o /tmp/sonar-scanner.zip \
    && unzip -q /tmp/sonar-scanner.zip -d /opt \
    && ln -s "/opt/sonar-scanner-${SONAR_SCANNER_VERSION}-linux-x64/bin/sonar-scanner" /usr/local/bin/sonar-scanner

# Install OWASP ZAP for security testing.
RUN curl -sSL --location \
        "https://github.com/zaproxy/zaproxy/releases/download/v${ZAP_VERSION}/ZAP_${ZAP_VERSION}_Linux.tar.gz" \
        -o /tmp/zap.tar.gz \
    && mkdir -p /opt/zaproxy \
    && tar -xzf /tmp/zap.tar.gz -C /opt/zaproxy --strip-components=1 \
    && ln -s /opt/zaproxy/zap-baseline.py /usr/local/bin/zap-baseline.py \
    && ln -s /opt/zaproxy/zap.sh /usr/local/bin/zap.sh \
    && rm /tmp/zap.tar.gz

# Create non-root runner user and add to docker group.
RUN adduser --disabled-password --gecos "" runner \
   && usermod -aG docker runner

# Switch to root to install runner agent dependencies.
USER root

# Pin both the version and its published SHA256 so the build fails fast if the
# downloaded archive does not match — no second network request needed.
# 
# To upgrade: update RUNNER_VERSION and set RUNNER_SHA256 to the matching
# linux-x64 hash from https://github.com/actions/runner/releases
ARG RUNNER_VERSION=2.334.0
ARG RUNNER_SHA256=048024cd2c848eb6f14d5646d56c13a4def2ae7ee3ad12122bee960c56f3d271

WORKDIR /actions-runner

# Download, verify, and extract the runner package.
RUN ARCHIVE="actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz" \
    && curl -fsSL \
         "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/${ARCHIVE}" \
         -o /tmp/runner.tar.gz \
    && echo "${RUNNER_SHA256}  /tmp/runner.tar.gz" | sha256sum --check --status \
    && tar xzf /tmp/runner.tar.gz -C /actions-runner \
    && rm /tmp/runner.tar.gz

# Install .NET / libicu runner dependencies (idempotent, handles Debian/RHEL/SUSE).
RUN ./bin/installdependencies.sh

# Copy the entrypoint that handles registration and lifecycle management.
COPY runner-entrypoint.sh /actions-runner/runner-entrypoint.sh
RUN chmod +x /actions-runner/runner-entrypoint.sh \
    && chown -R runner:runner /actions-runner

# Drop back to the non-root runner user (inherited from general-runner).
USER runner

ENTRYPOINT ["/actions-runner/runner-entrypoint.sh"]
