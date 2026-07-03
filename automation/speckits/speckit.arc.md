# Speckit: ARC Management

Reference guide for operating the **Actions Runner Controller (ARC)** in
Panoptes. ARC is the Kubernetes-native GitHub Actions runner autoscaler deployed
on the local kind cluster. Runners are ephemeral pods — ARC creates them when a
job is queued and destroys them on completion.

> **Important:** Act (`make dotnet`, `make matrix`, etc.) does **not** use ARC
> runners. ARC only receives jobs dispatched through `github.com`. Use the two
> systems in parallel: Act for local simulation, ARC for real dispatches.

---

## Infrastructure location

```
infrastructure/
├── clusters/local/        ← kind cluster (prerequisite — must be up first)
└── arc/                   ← this module
    ├── arc.mk             ← all Make targets (MODE=local default)
    ├── main.tf            ← provider config + module call
    ├── variables.tf / outputs.tf / versions.tf
    ├── module/            ← shared Terraform (controller + runner sets)
    │   └── values/runner-set.yaml.tpl
    ├── charts/            ← cached .tgz files (gitignored, re-downloadable)
    ├── local/             ← local-mode workspace
    │   ├── local.tfvars       ← committed defaults (safe to review)
    │   ├── secrets.tfvars     ← gitignored — GitHub App / PAT credentials
    │   └── LOCAL_GUIDE.md
    ├── enterprise/        ← enterprise-mode workspace
    │   ├── enterprise.tfvars.example
    │   ├── secrets.tfvars.example
    │   └── ENTERPRISE_GUIDE.md
    └── scripts/           ← local helper scripts
```

All Make targets delegate to `infrastructure/arc/arc.mk` via the root Makefile.

---

## Modes

| Mode | Target | Config files |
|---|---|---|
| `local` (default) | Local kind cluster | `local/local.tfvars` + `local/secrets.tfvars` |
| `enterprise` | Any Kubernetes cluster | `enterprise/enterprise.tfvars` + `enterprise/secrets.tfvars` |

Switch modes by passing `MODE=enterprise` to any target. The root Makefile always
uses `MODE=local` for bare `arc-*` targets.

---

## First-time setup (local)

```sh
# 1. Ensure the kind cluster is running
make apply

# 2. Build and load the ARC runner image
make arc-runner-build
make arc-load-images

# 3. Create secrets file from the template
cp infrastructure/arc/local/secrets.tfvars.example \
   infrastructure/arc/local/secrets.tfvars
$EDITOR infrastructure/arc/local/secrets.tfvars
# Fill in either github_token (PAT) or the three GitHub App fields

# 4. Review local.tfvars — key fields:
#   github_config_url  = your org or repo URL
#   runner_scale_set_name = label used in runs-on: in your workflows
# (already committed with safe defaults)

# 5. Full bootstrap
make arc-setup       # pulls charts + loads images + terraform apply

# 6. Verify
make arc-validate    # checks GitHub App auth, scale set, listener health
make arc-status      # Helm release status + pod summary
make arc-runners     # list runner pods
```

---

## Daily operations

| Goal | Command |
|---|---|
| Deploy / re-apply changes | `make arc-apply` |
| Tear down ARC | `make arc-destroy` |
| Helm release status | `make arc-status` |
| Runner pods | `make arc-runners` |
| Controller logs | `make arc-logs` |
| Cluster events | `make arc-events` |
| Full debug snapshot | `make arc-debug` |
| Validate credentials + listener | `make arc-validate` |

---

## Post-restart recovery

After rebooting the machine or restarting Docker, ARC requires manual recovery:

```sh
# 1. Restart the kind cluster (starts automatically if Docker restart=unless-stopped)
#    If it doesn't start: make apply

# 2. Verify cluster is reachable
make status

# 3. Re-apply ARC (forces token refresh)
make arc-apply

# 4. Validate
make arc-validate
```

**Why:** ARC's GitHub App tokens expire. `make arc-apply` triggers Terraform to
reconcile the Helm release, which causes ARC to re-request a fresh token.

---

## Credentials management

Credentials live in `infrastructure/arc/local/secrets.tfvars` (gitignored).
Never commit this file.

### GitHub App authentication (recommended)

```hcl
auth_type                  = "app"
github_app_id              = "1234567"
github_app_installation_id = "987654321"
github_app_private_key     = <<-EOT
-----BEGIN RSA PRIVATE KEY-----
<paste key here>
-----END RSA PRIVATE KEY-----
EOT
```

Required app permissions: **Actions** (read/write), **Administration** (read/write for self-hosted runners).

### PAT authentication

```hcl
auth_type    = "pat"
github_token = "ghp_xxxxxxxxxxxx"
```

Required PAT scopes: `repo` (repo runners) or `manage_runners:org` (org runners).

### Rotating credentials

1. Generate a new key / token in GitHub
2. Update `infrastructure/arc/local/secrets.tfvars`
3. Run `make arc-apply`

---

## Runner pools

Each entry in `runner_pools` (in `local/local.tfvars`) becomes one independent
Helm release and one GitHub-registered scale set.

```hcl
runner_pools = {
  "arc-runner-set" = {
    namespace             = "arc-runners"
    runner_scale_set_name = "panoptes-arc-local"   # ← runs-on: label
    runner_image          = "panoptes/arc-runner:1.0"
    container_mode        = "dind"
    min_runners           = 0
    max_runners           = 5
  }
}
```

**Adding a pool:** add another entry and `make arc-apply`. Removing an entry
removes the scale set from GitHub. Renaming `runner_scale_set_name` requires
updating your workflow's `runs-on:` label.

**Changing the runner image:**
```sh
make arc-runner-build        # builds PROJECT_NAME/arc-runner:PROJECT_VERSION
make arc-load-images         # loads into kind
make arc-apply               # reconciles the Helm release
```

---

## Runner image

The ARC runner image (`infrastructure/images/arc_runner.dockerfile`) extends the
official `ghcr.io/actions/actions-runner` with the full CI toolchain (.NET, JDK,
Python, Node, etc.).

The image is project-specific and must be built locally — it is not published to
any registry.

```sh
make arc-runner-build        # first-time or after base changes
make arc-runner-rebuild      # full --no-cache rebuild
make arc-load-images         # load latest into kind
```

Image name is derived from `project.env`: `$(PROJECT_NAME)/arc-runner:$(PROJECT_VERSION)`.

---

## Using ARC runners in workflows

```yaml
jobs:
  build:
    runs-on: panoptes-arc-local   # matches runner_scale_set_name in local.tfvars
```

Run `make arc-output` to see the exact label for each pool.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `401 Unauthorized` after restart | App token expired | `make arc-apply` |
| Runner pods stuck in `Pending` | Image not in kind or node pressure | `make arc-load-images`, then check `make arc-events` |
| `ImagePullBackOff` | Controller image not in kind | `make arc-load-images` |
| Runner exits code 0 immediately | Missing `command: [/home/runner/run.sh]` in runner-set.yaml.tpl | Verify `module/values/runner-set.yaml.tpl` has the `command:` block |
| `failed to acquire listener` | Token already consumed / expired | Rotate credentials and `make arc-apply` |
| `runs-on` jobs not picked up | Scale set name mismatch | Check `runner_scale_set_name` vs workflow `runs-on:` |
| `connection reset` during chart download | ghcr.io CDN flakiness | `arc-pull-charts` retries automatically (5×) |

Full snapshot for debugging:
```sh
make arc-debug     # releases + pods + events
make arc-validate  # credentials + listener health
```

---

## Teardown

```sh
make arc-destroy          # removes ARC Helm releases only; cluster untouched
make clean --no-cluster   # full cleanup except kind cluster
make clean-all            # everything including kind cluster
```

---

## Reference

- Module-level details: `infrastructure/arc/speckit.arc.md`
- Local mode guide: `infrastructure/arc/local/LOCAL_GUIDE.md`
- Enterprise mode guide: `infrastructure/arc/enterprise/ENTERPRISE_GUIDE.md`
- Configuration variables: `infrastructure/arc/variables.tf`
