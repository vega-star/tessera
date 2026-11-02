# Speckit: Local Infrastructure

Use this guide when changing Terraform-managed infrastructure in Tessera.
First identify the existing module responsible for the resource; do not create
or reference an `infrastructure/local/` directory, which is not part of the
current repository layout.

## Current infrastructure layout

```text
infrastructure/
├── clusters/
│   ├── local/                 # kind cluster and local application deployment
│   └── remote/                # reserved for future work
├── chart/                     # application Helm chart
├── images/                    # Docker image definitions
└── runners/
    ├── arc/                   # shared ARC Terraform root and module
    └── self-host/             # Docker-based self-hosted runner
```

The local cluster uses **kind**, not minikube. Its Terraform root is
`infrastructure/clusters/local/`; its convenience targets are in
`infrastructure/clusters/local/local.mk`. ARC uses one Terraform root at
`infrastructure/runners/arc/`, with `MODE=local` or `MODE=enterprise`
selecting the configuration and credentials under the corresponding
subdirectory.

## Before changing infrastructure

1. Read the module's `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`,
   and Makefile (if present).
2. Check the actual provider, state, kubeconfig, cluster, and chart paths.
3. Determine whether the change belongs in an existing module or requires a
   new, independently managed Terraform root.
4. Preserve the repository's exact provider versions and explicit variable
   types/descriptions.

Do not read, edit, commit, or overwrite local Terraform state or credential
files. Do not apply or destroy infrastructure unless the user explicitly asks.

## Adding an independent Terraform root

Place a new root under the appropriate `infrastructure/<domain>/` directory,
not in a speculative directory such as `infrastructure/local/`. Keep each root
small and self-contained:

```text
<module>/
├── main.tf
├── variables.tf
├── outputs.tf
└── versions.tf
```

Keep provider and Terraform version requirements in `versions.tf`. Give every
variable an explicit type and description. Use local state unless the user
specifies a shared backend, and ensure state/cache exclusions are covered by
the root `.gitignore`.

## Validate changes

Format and validate from the actual Terraform root:

```sh
terraform -chdir=<existing-module-path> fmt -check -recursive
terraform -chdir=<existing-module-path> init -backend=false
terraform -chdir=<existing-module-path> validate
```

For the local cluster root, use `make -C infrastructure/clusters/local plan`
to inspect a plan. Review all proposed replacements or deletions with the user
before applying them. For ARC, consult
`infrastructure/runners/arc/speckit.arc.md` and use `arc.mk` with an explicit
`MODE` when working outside the local default.

## Checklist

- [ ] The change uses an existing, verified module path.
- [ ] Provider versions and variable declarations follow module conventions.
- [ ] Generated state, credentials, and cached charts remain untracked.
- [ ] Terraform formatting, initialization, and validation succeed.
- [ ] Any destructive plan is reviewed and explicitly authorized.
- [ ] Related Makefile targets and documentation point to real paths.
