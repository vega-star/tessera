# Speckit: Actions Runner Controller (ARC)

Use this guide when modifying ARC configuration or its Terraform module.
Tessera supports local deployment to kind and enterprise deployment to a
Kubernetes cluster through the same Terraform root.

## Current layout

```text
infrastructure/runners/arc/
├── arc.mk
├── main.tf
├── variables.tf
├── outputs.tf
├── versions.tf
├── module/
├── local/
│   ├── local.tfvars.example
│   ├── secrets.tfvars.example
│   └── LOCAL_GUIDE.md
├── enterprise/
│   ├── enterprise.tfvars.example
│   ├── secrets.tfvars.example
│   └── ENTERPRISE_GUIDE.md
└── scripts/
```

`charts/`, `*.tfvars`, and Terraform state are generated or environment-specific
and must remain untracked. Do not add real tokens or private keys to examples.

## Configuration and commands

`arc.mk` uses `MODE=local` by default. It selects `<mode>/<mode>.tfvars` and
`<mode>/secrets.tfvars`. Local settings target the kind cluster provisioned by
`infrastructure/clusters/local/`; enterprise settings use the supplied
kubeconfig and context.

For local deployment, the root Makefile exposes the `arc-*` targets with
`MODE=local` and `arc-setup` performs the bootstrap. For enterprise deployments,
run the sub-Makefile directly with an explicit mode:

```sh
make -C infrastructure/runners/arc -f arc.mk arc-apply MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-validate MODE=enterprise
```

Use the matching guide before changing settings:

- [Local guide](local/LOCAL_GUIDE.md)
- [Enterprise guide](enterprise/ENTERPRISE_GUIDE.md)
- [Mode overview](INSTRUCTIONS.md)

## Change procedure

1. Confirm the real location of every tfvars, secrets, chart, and script file.
2. Keep local and enterprise settings in their respective subdirectories.
3. Add runner pools through the existing `runner_pools` variable; do not
   duplicate Helm resources or Terraform roots.
4. Keep authentication data in ignored `secrets.tfvars` files or environment
   variables. Never include credentials in examples or logs.
5. Preserve the shared `module/` boundary and pinned provider/chart versions.
6. Validate with `terraform -chdir=infrastructure/runners/arc fmt -check
   -recursive`, `terraform init -backend=false`, and `terraform validate`.
7. Do not apply or destroy a cluster unless the user explicitly requests it.

## Checklist

- [ ] `MODE` selects the intended configuration and cluster.
- [ ] All referenced files exist under `local/`, `enterprise/`, or `scripts/`.
- [ ] Secrets and Terraform state remain untracked.
- [ ] Runner labels match the `runs-on` values used by workflows.
- [ ] Terraform formatting and validation pass.
- [ ] User approval is obtained before any apply or destroy operation.
