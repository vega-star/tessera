# Speckit: Automation Scripts

This speckit covers the two operational scripts in `automation/scripts/` and the
dependency manifest at `automation/env/pkglist`. Together they handle host
environment setup and full teardown for the Tessera local development stack.

---

## Overview

| Script | Makefile target(s) | Purpose |
|---|---|---|
| `automation/scripts/setup.sh` | `make setup` | Install missing host tools, start services |
| `automation/scripts/clean.sh` | `make clean`, `make clean-all` | Tear down services, reclaim disk |
| `automation/env/pkglist` | read by `setup.sh` | Canonical list of host tool requirements |

Both scripts:
- Set `REPO_ROOT` from the script path (`dirname "$0"/../..`) and `cd` to it so all
  relative paths are safe regardless of where the caller invoked them from.
- Use `set -Eeuo pipefail` — any unhandled error aborts immediately.
- Target **Debian/Ubuntu** (apt). Binary installs fall back to direct downloads
  where apt is not appropriate (kind, kubectl, act).
- Are idempotent: re-running them on an already-configured machine is safe.

---

## `automation/env/pkglist`

The dependency manifest. One entry per line, `#`-prefixed lines are comments.

**Format**

```
name|min_version|required|description
```

| Field | Values | Notes |
|---|---|---|
| `name` | binary name | Must match the `_tool_version()` case in `setup.sh` |
| `min_version` | semver string | Compared with `sort -V`; use `0.0.0` for "any version" |
| `required` | `y` / `n` | `y` = setup fails if still missing after installs; `n` = optional, warning only |
| `description` | free text | Human-readable context; not parsed |

**Adding a new tool**

1. Add a line to `pkglist`:
   ```
   mytool|1.0.0|y|Short description of why this tool is needed
   ```
2. Add a `mytool)` case to `_tool_version()` in `setup.sh` that prints the
   installed version number to stdout (no `v` prefix, no extra text):
   ```bash
   mytool) mytool --version 2>/dev/null | awk '{print $2}' ;;
   ```
3. Add an install step (see **setup.sh — step structure** below).

---

## `setup.sh`

### Invocation

```sh
bash automation/scripts/setup.sh   # or: make setup
```

No flags. Each step skips itself when its tool is already present.

### Colour helpers

| Function | Colour | Typical use |
|---|---|---|
| `_step "…"` | bold | Section header |
| `_ok` | green | Step completed |
| `_skip` | dim | Tool already installed, nothing done |
| `_green` / `_yellow` / `_red` | — | Inline status messages |
| `_dim` | — | Version strings printed next to _skip |

### Step structure

Every install step follows this pattern:

```bash
# ── N. Tool name ──────────────────────────────────────────────────────────────
_step "Checking <tool>"
if command -v <tool> >/dev/null 2>&1; then
  _dim "   $(<tool> --version)"
  _skip
else
  echo "   Installing <tool>..."
  # ... install commands ...
  _ok
fi
```

For apt-backed tools the guard also checks whether the base utilities are present
before calling `apt-get` (step 1 only), so `apt-get update` is never run
unnecessarily.

Base packages use the configured Debian/Ubuntu repositories. Compose is detected
with `docker compose version`, not the legacy `docker-compose` executable.
When Compose is missing, setup selects an available APT candidate:
`docker-compose-v2` first, then `docker-compose-plugin`. If neither exists,
setup fails with repository configuration guidance; it does not silently add
third-party repositories or install Compose v1. An existing Docker CLI is
preserved even when the daemon is stopped. APT installation errors remain visible.

Before building images, setup requires Docker access as the current user.
Sudo-only access produces an error and remediation guidance rather than
continuing into Compose commands that would fail.

Setup also checks `credsStore` and per-registry `credHelpers` in
`${DOCKER_CONFIG:-$HOME/.docker}/config.json`. If a configured
`docker-credential-*` executable is missing (for example, `desktop.exe` in WSL),
setup warns and uses a temporary Docker config without those unavailable helpers.
The original config is unchanged; stored auth entries, working helpers, contexts,
CLI plugins and Buildx state remain available. The temporary config is removed
on exit, including on build failure. Credentials held only by a missing helper
cannot be used; private images may require restoring that helper and re-running
setup. Invalid credential configuration stops setup with an error.

### Dependency snapshot and final validation

Step 0 calls `_print_dep_table` before any installs — informational, never fails.
The final step calls it again after all installs and exits non-zero if any
**required** tool is still missing or below its minimum version.

### `_print_dep_table` internals

Reads `automation/env/pkglist` line-by-line, calls `_tool_version <name>` for
each entry, and compares with `_ver_gte installed min`. Prints a four-column
table (TOOL / REQUIRED / INSTALLED / STATUS) with colour-coded status icons.
Returns the count of required tools that failed the check as its exit code.

### Adding a new service to the services step (step 9)

The services step calls `docker compose`. To start a new service automatically:

1. Add the service to `docker-compose.yml`.
2. Add it to the `docker compose up -d` call in step 9:
   ```bash
   docker compose up -d sonarqube zap <new-service> 2>&1 | sed 's/^/   /'
   ```
3. If the service requires a build step, add it to the `--profile build build`
   line or create a separate `build` profile entry in `docker-compose.yml`.

---

## `clean.sh`

### Invocation

```sh
bash automation/scripts/clean.sh          # prompts for confirmation
bash automation/scripts/clean.sh --force  # skip prompt
make clean                                # soft clean (no volumes, cache, cluster)
make clean-all                            # full teardown
```

`make clean` passes `--no-volumes --no-cache --no-cluster`.
`make clean-all` passes no flags (all sections run).
Both pass `--force` when `FORCE=1` is set.

Compose teardown uses the same `docker compose` v2 command as setup. Failures
are reported without a misleading success message; other cleanup sections
continue and the final summary records the error.

### Section flags

| Flag | Variable | Default | Skips |
|---|---|---|---|
| `--no-volumes` | `DO_VOLUMES=0` | run | Compose named volumes |
| `--no-arc` | `DO_ARC=0` | run | ARC Helm releases (`arc.mk arc-destroy MODE=local`) |
| `--no-cluster` | `DO_CLUSTER=0` | run | kind cluster (`terraform destroy` + `kind delete`) |
| `--no-cache` | `DO_CACHE=0` | run | Docker builder prune + Go cache |

### Section execution order

1. **compose** — `docker compose down --remove-orphans` (always runs)
2. **runner** — stop/remove `tessera-runner` container (always runs)
3. **arc** — `make -C infrastructure/runners/arc -f arc.mk arc-destroy MODE=local`; skipped automatically if kind is unreachable
4. **volumes** — remove named Compose volumes
5. **artifacts** — delete `.outputs/`
6. **charts** — delete pre-pulled ARC chart tarballs
7. **cluster** — `terraform destroy` in `infrastructure/clusters/local` +
   `kind delete cluster` fallback; skipped if no `terraform.tfstate` is found
8. **cache** — `docker builder prune` + `go clean -cache`

### Adding a new cleanup section

1. Add a flag variable at the top of the script:
   ```bash
   DO_MYSERVICE=1
   ```
2. Add the flag parser in the `for arg in "$@"` loop:
   ```bash
   --no-myservice) DO_MYSERVICE=0 ;;
   ```
3. Add the section body in execution order:
   ```bash
   if [ "$DO_MYSERVICE" -eq 1 ]; then
     _step "Removing myservice"
     # ... cleanup commands ...
     _ok
   fi
   ```
4. Update the header comment block and the help text in the root `Makefile` if
   `make clean` or `make clean-all` semantics change.

---

## Script regression checks

Run `python3 -m unittest discover -s automation/tests -v` and
`bash -n automation/scripts/setup.sh automation/scripts/clean.sh`.
The regression tests mock APT, Docker, and service commands; they do not install
packages, start services, or remove local resources.

## Design constraints

- **No dry-run mode in setup.sh.** Each step skips itself when its tool is already
  present, so re-running is safe and fast. A dry-run would duplicate that logic
  without adding value.
- **No workspace file creation in setup.sh.** `local.env` is committed. Credential
  templates live in `.credentials/` which is gitignored and created by the user.
- **Simplicity over completeness.** These scripts cover the happy path on a fresh
  Debian/Ubuntu machine. Edge-cases (non-apt distros, air-gapped networks) are
  documented as manual steps, not automated.
- **Colour helpers must match between scripts.** `setup.sh` and `clean.sh` share
  the same `_step`, `_ok`, `_green`, `_yellow`, `_red`, `_dim`, `_bold` palette
  so the terminal output looks consistent across both.
