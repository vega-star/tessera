# Local GitHub Actions runner image for Panoptes project.
#
# Extends the Panoptes CI tools image (general-runner) with the GitHub Actions runner agent.
# Use this Dockerfile if you already have a general-runner image built locally.
#
# Build arguments:
#   BASE_IMAGE      — base image to extend        (default: panoptes/general-runner:1.0)
#   RUNNER_VERSION  — runner release to download  (default: 2.334.0)
#   RUNNER_SHA256   — SHA256 of the linux-x64 archive for that version
#                     Update both values together from https://github.com/actions/runner/releases
#
# Required environment variables at runtime:
#   GITHUB_URL    — repository or organisation URL to register against
#   RUNNER_TOKEN  — time-limited registration token from GitHub
#
# Optional environment variables at runtime:
#   RUNNER_NAME   — runner display name (default: panoptes-runner)
#   RUNNER_LABELS — comma-separated labels (default: self-hosted,linux,panoptes)

ARG BASE_IMAGE=panoptes/general-runner:1.0
FROM ${BASE_IMAGE}

# Switch to root to install runner OS-level dependencies.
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
