# Speckit: Self-Hosted Runner

Use this guide to maintain the Docker-based GitHub Actions runner in
`infrastructure/runners/self-host/`. This runner is separate from the ARC
deployment under `infrastructure/runners/arc/`.

## Current implementation

- `runner.dockerfile` builds the runner image used by the root Makefile.
- `local-runner.dockerfile` is an alternate local image definition.
- `runner-entrypoint.sh` registers the runner and handles its lifecycle.
- The root `Makefile` provides `runner-build`, `runner-rebuild`, `runner-start`,
  `runner-stop`, `runner-logs`, and related targets.

The current implementation supports Docker-based registration. Do not document
or add a Kubernetes/Helm deployment for this runner unless the corresponding
manifests and lifecycle support are added to the repository.

## Build and run

Build the base image and runner image from the repository root:

```sh
make build
make runner-build
```

Create a short-lived registration token in the target repository or
organization settings, then start the runner:

```sh
make runner-start \
  GITHUB_URL=https://github.com/<owner>/<repository> \
  RUNNER_TOKEN=<registration-token>
```

The URL scope must match the source of the token. Use an organization URL for
an organization-level runner and an owner/repository URL for a repository-level
runner. Do not save the token in the repository.

Use `make runner-status` and `make runner-logs` to check the container, and
`make runner-stop` to stop and deregister it.

## Security requirements

- Use self-hosted runners only with repositories and workflows that are trusted.
- Never expose a runner with Docker socket access to untrusted pull requests.
- Keep registration tokens short-lived and out of source control.
- Preserve the non-root runner configuration and image checksum verification.
- Prefer ARC for Kubernetes deployments and automatic scaling.

## Validation

Check that the Docker build context and Dockerfile paths in the root Makefile
exist. Validate the image build when Docker and the required network access are
available. Do not register a runner or start a container unless the user asks.
