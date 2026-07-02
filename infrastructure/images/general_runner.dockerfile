# Represents the runner environment for GitHub Actions for the CI/CD pipeline of the Panoptes project.
# Any additional tools required by the GitHub Actions used in the workflow should be added here.
# This ensures they are available when running the actions locally with act or in the GitHub-hosted runners.
FROM mcr.microsoft.com/dotnet/sdk:8.0-jammy

ENV SONAR_SCANNER_VERSION=6.2.1.4610
ENV ZAP_VERSION=2.17.0
ENV KUBECTL_VERSION=v1.30.2
ENV HELM_VERSION=v3.16.1
ENV KIND_VERSION=v0.24.0
ENV TERRAFORM_VERSION=1.9.8
ENV DEBIAN_FRONTEND=noninteractive

# Keep the image small while providing tools required by common GitHub Actions.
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
    && rm -rf /var/lib/apt/lists/* \
    && pip3 install --no-cache-dir yamllint

# Install yq for YAML processing in CI workflows.
RUN wget https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64 -O /usr/local/bin/yq &&\
    chmod +x /usr/local/bin/yq

# Install Docker to provision containers for testing and deployment actions.
# This is required for actions that use Docker to build images, run tests in containers, or deploy to container platforms.
RUN curl -fLo docker.tgz https://download.docker.com/linux/static/stable/x86_64/docker-20.10.8.tgz \
   && tar zxvf docker.tgz \
   && mv docker/* /usr/bin/ \
   && rm -rf docker.tgz

# Install Snyk CLI globally to support actions that use it for security scanning.
RUN npm install -g snyk

# JavaScript actions executed by act require a node binary in the runner container.
RUN curl -fsSL https://nodejs.org/dist/v20.19.0/node-v20.19.0-linux-x64.tar.xz \
    | tar -xJ -C /usr/local --strip-components=1

# Install Kubernetes tooling used by local deployment workflows.
RUN curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl" -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl \
    && curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" -o /tmp/helm.tar.gz \
    && tar -xzf /tmp/helm.tar.gz -C /tmp \
    && mv /tmp/linux-amd64/helm /usr/local/bin/helm \
    && chmod +x /usr/local/bin/helm \
    && rm -rf /tmp/helm.tar.gz /tmp/linux-amd64 \
    && curl -fsSL "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64" -o /usr/local/bin/kind \
    && chmod +x /usr/local/bin/kind

# Install sonar-scanner CLI globally to support SonarQube analysis in actions that require it.
RUN curl -sSL "https://binaries.sonarsource.com/Distribution/sonar-scanner-cli/sonar-scanner-cli-${SONAR_SCANNER_VERSION}-linux-x64.zip" -o /tmp/sonar-scanner.zip \
    && unzip -q /tmp/sonar-scanner.zip -d /opt \
    && ln -s "/opt/sonar-scanner-${SONAR_SCANNER_VERSION}-linux-x64/bin/sonar-scanner" /usr/local/bin/sonar-scanner

# Install OWASP ZAP for baseline pen-testing.
RUN curl -sSL --location \
        "https://github.com/zaproxy/zaproxy/releases/download/v${ZAP_VERSION}/ZAP_${ZAP_VERSION}_Linux.tar.gz" \
        -o /tmp/zap.tar.gz \
    && mkdir -p /opt/zaproxy \
    && tar -xzf /tmp/zap.tar.gz -C /opt/zaproxy --strip-components=1 \
    && ln -s /opt/zaproxy/zap-baseline.py /usr/local/bin/zap-baseline.py \
    && ln -s /opt/zaproxy/zap.sh /usr/local/bin/zap.sh \
    && rm /tmp/zap.tar.gz

# Add a non-root user to run the actions, as GitHub Actions runners do not run as root for security reasons.
RUN adduser --disabled-password --gecos "" runner \
   && usermod -aG docker runner
USER runner

CMD ["bash"]