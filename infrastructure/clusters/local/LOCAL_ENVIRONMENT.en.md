# Local environment

**Language:** [Português (Brasil)](LOCAL_ENVIRONMENT.md) | English

This directory contains Tessera's local infrastructure, provisioned with
Terraform and [kind](https://kind.sigs.k8s.io/). The stack configures:

- a local kind cluster;
- container image creation/loading;
- a Kubernetes namespace;
- application deployment through the Helm chart.

`infrastructure/clusters/remote/` is reserved for a future remote-cluster
implementation.

## Files

- [`main.tf`](main.tf): cluster and application resources.
- [`variables.tf`](variables.tf): stack inputs.
- [`outputs.tf`](outputs.tf): cluster name, context, namespace, and URL.
- [`versions.tf`](versions.tf): Terraform and provider requirements.
- [`local.mk`](local.mk): targets for initializing and operating the stack.
- [`.tfvars`](.tfvars): local defaults.
- [`../../chart/Chart.yaml`](../../chart/Chart.yaml): application chart metadata.

## Prerequisites

Install these tools on the host that runs the infrastructure:

- Docker;
- kind;
- kubectl;
- Helm;
- Terraform.

## How it works

Terraform performs these steps:

1. Creates or reuses the kind cluster with a NodePort-to-host-port mapping.
2. Loads the configured image into the cluster.
3. Ensures the selected Kubernetes namespace exists.
4. Installs or upgrades the Helm release.

The default local kubeconfig is `.kube/config`, inside this directory, so the
stack does not modify the user's `~/.kube/config`.

## Local variables

The default values file is [`.tfvars`](.tfvars). Adjust the image, release,
cluster, and port values for the service being deployed.

If the configured image is unavailable locally, the stack attempts to build a
fallback image from a base image already present in Docker. This keeps the
workflow testable without a remote registry.

## Commands

From the repository root, the root Makefile forwards these targets to
`local.mk`:

```sh
make init
make plan
make apply
make output
make status
make pods
make services
```

You can also run a target directly:

```sh
make -C infrastructure/clusters/local -f local.mk plan
```

Use `make destroy` to remove Terraform-managed resources. Use
`make cluster-delete` to remove the kind cluster as well, after reviewing what
will be deleted.

## CI/CD integration

The CD workflow in
[`local-cd.yml`](../../../.github/workflows/local-cd.yml)
calls the
[`deploy-via-helm`](../../../organizations/Local-Actions/deploy-via-helm/action.yml)
action. The action prepares the image and runs Terraform in
`infrastructure/clusters/local/`.

## Name migration

The project and its default values were renamed from Panoptes to Tessera.
Existing local Terraform state and clusters may still use the previous names.
Review the plan and decide how to migrate or recreate the cluster before
running `apply` or `destroy`; resources are not removed automatically.

## Future evolution

When `infrastructure/clusters/remote/` is implemented, it should preserve
equivalent concepts—cluster, image, namespace isolation, and Helm lifecycle—
without sharing local state.
