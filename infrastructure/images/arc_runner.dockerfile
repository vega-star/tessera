# ARC scale-set runner image.
# Slightly different from general-runner, which is used for local development and testing.
# Requires the official ARC runner agent from ghcr.io/actions/actions-runner, which is copied into the image in a multi-stage build.
#
# Multi-stage build:
#   Stage 1 (arc-base)  — the official ARC runner agent from ghcr.io/actions/actions-runner
#   Stage 2 (final)     — panoptes/general-runner:1.0 with the ARC agent overlaid
#
# This ensures the toolchain (.NET, JDK, Python, Node, Snyk, SonarScanner, etc.)
# stays in sync with general-runner automatically — only one dockerfile to update
# when tools change.
#
# Build:
#   make arc-runner-build          (rebuild with cache)
#   make arc-runner-rebuild        (rebuild without cache)
#
# Consumed by:
#   infrastructure/runners/arc/local/local.tfvars  → runner_image

FROM ghcr.io/actions/actions-runner:latest AS arc-base

FROM panoptes/general-runner:1.0

USER root

# Copy the ARC runner agent (binary, scripts, externals, k8s helpers) from the
# official base image into the home directory that general-runner already owns.
# --chown uses the runner user/group name as defined in general-runner.
COPY --from=arc-base --chown=runner:runner /home/runner/ /home/runner/

USER runner
