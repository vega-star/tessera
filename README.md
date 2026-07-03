# Panoptes - Modular Actions Testing Framework

Panoptes is a project intended to develop, test, and validate GitHub Actions **fully locally** using [Act from Nektos](https://github.com/nektos/act) coupled with Terraform, custom images, and more.

The goal of this framework is to enable rapid development and testing of GitHub Actions in a local environment before applying them to a live enterprise environment, which reduces the risk of introducing errors or disruptions on a secure production system when the environment is provided.

The repository is structured as a monorepo with multiple sample projects in different languages, all sharing a common CI/CD pipeline defined via reusable GitHub Actions and workflows.

The infrastructure for testing the actions runs locally using Terraform and minikube.

## Repository layout

- `organizations/`: represents the GitHub organizations which contain the reusable actions and workflows. This mirrors how the code would be organized in a live enterprise environment.
  - `Local-Actions/`: atomic composite actions organized by concern (e.g. `build-dotnet/`, `snyk-sast/`, `sonarqube-ql/`, `self-update-local/`). See `speckit.actions.md`.
  - `Local-Automation/`: platform-level automation workflows, such as `manage-repos/` which provisions GitHub repositories via Terraform.
  - `Local-Core/`: orchestration layer.
    - `reusable-workflows/`: shared `workflow_call` workflows (`local-ci.yml`, `local-cd.yml`). See `speckit.reusable.md`.
    - `reusable-callers/`: canonical caller templates (`local-deploy-dev.yml`, `local-deploy-release.yml`, `local-self-update.yml`). See `speckit.callers.md`.
- `projects/`: sample projects in each language. Each project contains:
  - `repo.env` — repository-level variables (`LANGUAGE`, `LANGUAGE_VERSION`, `PROJECT_DIR`) that simulate GitHub `vars.*` when running locally with Act.
  - `.github/workflows/` — copies of the caller templates from `reusable-callers/`, kept in sync by `self-update-local`.
- `infrastructure/`: Terraform modules for the local minikube cluster and supporting services.
- `automation/`: speckits (task guides for agents and developers) and shared configuration.

## Pipeline architecture

The CI/CD pipeline is split into three layers:

```
projects/<project>/.github/workflows/local-deploy-*.yml   ← Callers (entry points)
  └─▶  organizations/Local-Core/reusable-workflows/local-ci.yml / local-cd.yml
         └─▶  organizations/Local-Actions/build-<lang>/, snyk-sast/, deploy-via-helm/, …
```

Callers are generic templates parameterised by `repo.env`. They call reusable workflows, which delegate all work to composite actions.

## Shared actions

- `organizations/Local-Actions/build-dotnet` / `build-python` / `build-java` / `build-node`
- `organizations/Local-Actions/deploy-via-helm`
- `organizations/Local-Actions/snyk-sast`, `snyk-init`, `owasp-pen-test`, `sonarqube-ql`, …
- `organizations/Local-Actions/self-update-local` — syncs canonical callers into project dirs
- `organizations/Local-Actions/modular-build` — language-agnostic build router

## Workflows

- `organizations/Local-Core/reusable-workflows/.github/workflows/local-ci.yml`: reusable language-aware CI workflow
- `organizations/Local-Core/reusable-workflows/.github/workflows/local-cd.yml`: reusable CD workflow (Helm deploy + OWASP ZAP)
- `.github/workflows/matrix-build/action.yml`: root matrix orchestrator running CI for all projects
- `organizations/Local-Core/reusable-callers/.github/workflows/local-*.yml`: canonical caller templates (source of truth)
- `projects/*/.github/workflows/local-*.yml`: per-project copies of the callers (managed by `self-update-local`)

## Run with Act

The Makefile provides convenient targets for running the CI matrix, building the runner image, and managing artifacts.

Show available helpers:

	make help

Run full monorepo matrix:

	make matrix

Dry-run full matrix:

	make matrix-dry

Run only one language project workflow:

	make dotnet
	make python
	make java

Dry-run one language project workflow:

	make dotnet-dry
	make python-dry
	make java-dry

List jobs from matrix workflow:

	make list

Artifacts are exported to `.outputs` by default via `--artifact-server-path`.

To clean artifacts:

	make clean

## Runner image

The Makefile builds and uses the local runner image `panoptes/general-runner:1.0` from the root `Dockerfile`.

The `.actrc` file configures Act to use the local runner image and sets the artifact export path, change as needed.

Build or rebuild the runner image:

	make image-build
	make image-rebuild

Open a shell in the runner image:

	make image-shell

Remove the local runner image:

	make image-remove

You can override Makefile variables when needed, for example:

	make RUNNER_IMAGE=panoptes/general-runner:dev image-build
	make ARTIFACT_DIR=.outputs matrix

The local `.actrc` maps `ubuntu-latest` to `panoptes/general-runner:1.0` and disables auto-pull.

You can still execute Act directly if preferred, but Make targets are preconfigured with the same workflow paths and artifact settings.

## Path customization

The reusable workflow accepts optional input overrides for .NET pathing:

- `dotnet_project_path`
- `dotnet_test_project_path`

This makes it easy to change project folder layout without rewriting workflow logic.

## ARC (Actions Runner Controller)

ARC is how Panoptes runs GitHub Actions jobs locally on a kind Kubernetes cluster via the [Actions Runner Controller](https://github.com/actions/actions-runner-controller) scale sets mode. Runners are ephemeral pods that ARC creates on demand when a job is queued and destroys when it completes.

### Prerequisites

The local kind cluster must be up before interacting with ARC:

        make apply          # create the cluster (one-time or after cluster-delete)
        make status         # verify cluster is ready

### First-time setup

1. Copy and fill in the credentials file:

        cp infrastructure/runners/arc/local/secrets.tfvars.example \
           infrastructure/runners/arc/local/secrets.tfvars
        # edit secrets.tfvars — add GitHub App ID, installation ID, and private key

2. Run the full bootstrap:

        make arc-setup

   This pulls the Helm chart tarballs, pre-loads the controller image into kind, and runs `terraform apply` to deploy the ARC controller and runner scale set.

3. Verify the listener is connected:

        make arc-status     # Helm release status + pod summary
        make arc-logs       # tail the controller logs

   You should see the listener pod in the `action-runner-controller` namespace with status `1/1 Running`.

### Runner image

The runner pods use a locally-built image (`panoptes/arc-runner:1.0`). Build and load it into kind:

        make arc-runner-build           # build the image from the dockerfile
        make arc-load-images            # load controller + runner images into kind

Rebuild from scratch (e.g. after updating the base image):

        make arc-runner-rebuild         # --no-cache build
        make arc-load-images

> The runner image is not on any public registry — it must be present in Docker and loaded into kind before `arc-apply`.

### Daily use

| Goal | Command |
|---|---|
| Deploy / re-apply changes | `make arc-apply` |
| Tear down ARC | `make arc-destroy` |
| Show Helm release status | `make arc-status` |
| Show current runner pods | `make arc-runners` |
| Tail controller logs | `make arc-logs` |
| Show cluster events | `make arc-events` |
| Full debug snapshot | `make arc-debug` |
| Validate credentials + listener | `make arc-validate` |

### Credentials

ARC uses a GitHub App for authentication. The app credentials live in `infrastructure/runners/arc/local/secrets.tfvars` (gitignored).

Required fields:

```hcl
github_app_id             = "123456"
github_app_installation_id = "987654321"
github_app_private_key    = <<-EOT
-----BEGIN RSA PRIVATE KEY-----
...
-----END RSA PRIVATE KEY-----
EOT
```

To get a new private key: GitHub → Settings → Developer settings → GitHub Apps → your app → **Private keys** → Generate a private key. Download the `.pem` file, paste its contents into `secrets.tfvars`, then run `make arc-apply`.

> If the listener pod crashes with `401 Unauthorized` after a machine restart, the private key in `secrets.tfvars` no longer matches the one registered with the GitHub App. Regenerate and update it as above.

### After a machine restart

The kind cluster container has `RestartPolicy: unless-stopped`, so it comes back when Docker starts. Kubernetes restores its state from etcd and ARC pods restart automatically — no manual steps are needed as long as the GitHub App credentials are valid.

If Docker Desktop is configured to start on Windows login, everything recovers without intervention.

If something looks off after restart:

        make arc-validate               # check credentials and listener health
        make arc-apply                  # re-reconcile if needed
