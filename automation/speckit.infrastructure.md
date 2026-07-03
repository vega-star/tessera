# Speckit: Add a Local Infrastructure Module

Use this speckit when provisioning a new piece of local infrastructure in the
Panoptes monorepo. All infrastructure is Terraform-managed and targets a local
minikube cluster or Docker daemon. Replace `<module>` with the kebab-case name
of the new module.

---

## Prerequisites

- The `cluster/` module has already been applied (`terraform apply`) so minikube
  is running with the `panoptes` profile.
- Docker is running (minikube uses the Docker driver).
- Terraform ≥ 1.7, minikube ≥ 1.33, kubectl, and helm are installed.

Verify:
```sh
minikube status --profile panoptes
terraform version
```

---

## Step 1 — Create the module directory

```sh
mkdir -p infrastructure/local/<module>
```

Module directory names must be `kebab-case`.

---

## Step 2 — Create `versions.tf`

This file contains only the `terraform {}` block. No resources, no variables.

```hcl
terraform {
  required_version = ">= 1.7.0"

  required_providers {
    # Include only the providers this module actually uses.
    # Pin to exact versions for reproducibility.

    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "2.30.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "2.13.2"
    }
    docker = {
      source  = "kreuzwerker/docker"
      version = "3.0.2"
    }
    minikube = {
      source  = "scott-the-developer/minikube"
      version = "0.3.10"
    }
  }
}
```

Remove any provider not used by this module.

---

## Step 3 — Create `variables.tf`

Every variable must have a `description` and explicit `type`.

```hcl
variable "namespace" {
  description = "Kubernetes namespace to deploy resources into."
  type        = string
  default     = "panoptes"
}
```

---

## Step 4 — Create `main.tf`

Define providers and resources. Configure providers to target the minikube cluster:

```hcl
provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "panoptes"   # minikube profile name
}

provider "helm" {
  kubernetes {
    config_path    = "~/.kube/config"
    config_context = "panoptes"
  }
}

provider "docker" {
  host = "unix:///var/run/docker.sock"
}
```

Add your resources below the provider blocks.

---

## Step 5 — Create `outputs.tf`

Export any values that sibling modules will need (e.g. service URLs, image names,
namespace names). Even if there are no outputs yet, create the file empty so the
layout is consistent.

```hcl
# outputs.tf
```

---

## Step 6 — Initialize and validate

```sh
cd infrastructure/local/<module>
terraform init
terraform validate
terraform plan
```

Fix all validation errors and plan warnings before applying. Confirm the plan shows
only the expected resources.

---

## Step 7 — Apply

```sh
terraform apply
```

For destructive changes, review the plan output carefully. The cluster must be
running before applying any module that targets it.

---

## Step 8 — Wire into the Makefile

Add per-module targets to the root `Makefile` so the module participates in
`make infra-up` and `make infra-down`.

```makefile
infra-<module>-init:
	cd infrastructure/local/<module> && terraform init

infra-<module>-up:
	cd infrastructure/local/<module> && terraform apply -auto-approve

infra-<module>-down:
	cd infrastructure/local/<module> && terraform destroy -auto-approve
```

Also add `infra-<module>-up` to the dependency list of the top-level `infra-up`
target, **after** any modules it depends on (e.g. `cluster` must come first).

---

## Step 9 — Update `.gitignore`

Ensure Terraform state and cache files are ignored. The root `.gitignore` should
already contain these — verify:

```
**/.terraform/
**/*.tfstate
**/*.tfstate.backup
**/.terraform.lock.hcl
```

If any are missing, add them.

---

## Checklist

- [ ] `infrastructure/local/<module>/` directory created
- [ ] `versions.tf` — only `terraform {}` block, all provider versions pinned exactly
- [ ] `variables.tf` — all variables typed and described
- [ ] `main.tf` — providers configured for `panoptes` minikube profile
- [ ] `outputs.tf` — exists (even if empty)
- [ ] `terraform validate` passes
- [ ] `terraform plan` reviewed and confirmed
- [ ] `terraform apply` succeeds
- [ ] Makefile targets added and `infra-up` dependency order is correct
- [ ] `.gitignore` covers all Terraform-generated files
