# Local Environment

This folder defines the local deployment environment for Panoptes.

The goal is to provision a persistent local backend target that behaves like a small cluster-backed environment instead of an ephemeral process started inside a CI runner. The local implementation uses Terraform to orchestrate:

- a local `kind` cluster
- image loading into that cluster
- namespace creation
- Helm-based application deployment

The `infrastructure/remote` folder is reserved for a later cloud-backed implementation with equivalent intent.

You can run local infrastructure commands either from this folder or directly from the repository root with `make apply`, `make plan`, and related targets.

## Prerequisites

Install these tools on the machine that runs the local infrastructure:

- `docker`
- `kind`
- `kubectl`
- `helm`
- `terraform`

You also need a locally buildable container image reference. In CI, the reusable deployment workflow builds that image from the downloaded artifact before Terraform runs.

## Folder Layout

- [main.tf](/home/caiov/sandbox/panoptes/infrastructure/local/main.tf): orchestrates cluster creation, image loading, namespace creation, and Helm deployment
- [variables.tf](/home/caiov/sandbox/panoptes/infrastructure/local/variables.tf): input variables for the stack
- [outputs.tf](/home/caiov/sandbox/panoptes/infrastructure/local/outputs.tf): useful outputs such as cluster name and local URL
- [versions.tf](/home/caiov/sandbox/panoptes/infrastructure/local/versions.tf): Terraform version and provider requirements
- [Makefile](/home/caiov/sandbox/panoptes/infrastructure/local/Makefile): convenience commands for init, plan, apply, destroy, and status checks
- [.tfvars](/home/caiov/sandbox/panoptes/infrastructure/local/.tfvars): local variable values for a concrete deployment
- [Chart.yaml](/home/caiov/sandbox/panoptes/infrastructure/chart/Chart.yaml): Helm chart metadata for the deployed application

## How It Works

Terraform manages the local lifecycle in four phases:

1. Create or reuse a `kind` cluster with a fixed NodePort to host-port mapping.
2. Load the tagged Docker image into the cluster.
3. Ensure the target Kubernetes namespace exists.
4. Deploy or upgrade the release with `helm upgrade --install`.

This design avoids the kubeconfig bootstrap problem that appears when Kubernetes or Helm Terraform providers are initialized before the cluster exists. Instead, Terraform uses `null_resource` plus `local-exec` to bootstrap the cluster and then uses `kubectl` and `helm` against the created context.

The local stack is also designed to recover from common local drift:

- if the `kind` cluster exists but the kubeconfig context is missing, Terraform exports the kubeconfig again
- if the requested image tag does not exist locally, Terraform builds a small fallback web image from an already-available local base image so `make apply` can still provision the environment end to end without requiring a registry pull
- if enabled, Terraform builds a custom kind node image from `infrastructure/images/cluster/Dockerfile` and uses it when creating the cluster

To avoid permission and lock issues in the user home directory, this local stack writes kubeconfig to `infrastructure/local/.kube/config` by default instead of `~/.kube/config`.

## Local Variables

The default local variable file is [`.tfvars`](/home/caiov/sandbox/panoptes/infrastructure/local/.tfvars).

Example values:

```hcl
project_key      = "test-app"
namespace        = "panoptes"
release_name     = "test-app-release"
image_repository = "panoptes/test-app"
image_tag        = "latest"
cluster_name     = "panoptes-local"
host_port        = 20080
node_port        = 30080
chart_path       = "../chart"
kubeconfig_path  = ".kube/config"
kind_node_image = "panoptes/kind-node:1.30"
cluster_image_build_enabled = true
cluster_image_dockerfile = "../images/cluster/Dockerfile"
cluster_image_context = "../images/cluster"
```

Update these values per service when you want to deploy a different application.

If `image_repository:image_tag` is already available locally, that image will be used. If it is missing, the stack builds a fallback placeholder image automatically so the infrastructure path remains testable.

## Common Commands

From [infrastructure/local](/home/caiov/sandbox/panoptes/infrastructure/local):

```bash
make init
make plan
make apply
make output
make status
```

From the repository root:

```bash
make plan
make apply
make status
```

To inspect the deployed workload directly:

```bash
kubectl --context kind-panoptes-local get pods -A
kubectl --context kind-panoptes-local -n panoptes get svc
helm --kube-context kind-panoptes-local list -A
```

To tear the environment down:

```bash
make destroy
make cluster-delete
```

`make destroy` removes the Terraform-managed deployment resources. `make cluster-delete` removes the `kind` cluster itself.

## CI/CD Integration

The reusable workflow at [service-deployment/action.yml](/home/caiov/sandbox/panoptes/organizations/Local-Core/reusables/service-deployment/action.yml) calls the deploy action at [deploy-via-helm/action.yml](/home/caiov/sandbox/panoptes/organizations/Local-Actions/deploy/deploy-via-helm/action.yml).

That action:

- builds an OCI image from the workflow artifact
- computes ports
- runs `terraform init` and `terraform apply` in [infrastructure/local](/home/caiov/sandbox/panoptes/infrastructure/local)
- exposes the application URL for downstream OWASP ZAP scanning

This means local CI no longer depends on an ephemeral `python -m http.server` process in the job container.

## Notes

- The application is exposed locally through `http://localhost:<host_port>` on the machine running the cluster.
- In the Act-based workflow, sibling containers reach that same service through the Docker bridge gateway plus the mapped host port.
- The local stack is intentionally simple and persistent; it is meant to model the deployment path, not production-grade cloud infrastructure.

## Next Evolution

When `infrastructure/remote` is implemented, it should mirror the same concepts:

- cluster target
- image-based release deployment
- namespace or environment isolation
- Helm-managed application lifecycle

That keeps local and remote deployment semantics aligned even if the underlying providers differ.
