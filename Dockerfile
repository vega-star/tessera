# Represents the runner environment for GitHub Actions for the CI/CD pipeline of the Panoptes project.
# Any additional tools required by the GitHub Actions used in the workflow should be added here.
# This ensures they are available when running the actions locally with act or in the GitHub-hosted runners.
FROM mcr.microsoft.com/dotnet/sdk:8.0-jammy

ENV DEBIAN_FRONTEND=noninteractive

# Keep the image small while providing tools required by common GitHub Actions.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        dotnet-sdk-8.0 \
        ca-certificates \
        curl \
        git \
        python3 \
        python3-pip \
        python3-venv \
        python-is-python3 \
        openjdk-21-jdk \
        maven \
        unzip \
        zip \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

# JavaScript actions executed by act require a node binary in the runner container.
RUN curl -fsSL https://nodejs.org/dist/v20.19.0/node-v20.19.0-linux-x64.tar.xz \
    | tar -xJ -C /usr/local --strip-components=1

# Install Snyk CLI globally to support actions that use it for security scanning.
RUN npm install -g snyk

CMD ["bash"]