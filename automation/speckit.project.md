# Speckit: Panoptes — Project Management & Fundamentals

Central reference for understanding, operating, and extending the **Panoptes**
local CI/CD monorepo. Read this first when onboarding or when you need a map of
where everything lives.

---

## What Panoptes is

Panoptes is a **locally-hosted DevSecOps monorepo** that replicates a real
enterprise CI/CD environment on a single developer machine. It provides:

- A local Kubernetes cluster (kind) for container workloads
- A full GitHub Actions pipeline running locally via **Act** (for simulation)
- **ARC** (Actions Runner Controller) for dispatching real GitHub Actions jobs
  on Kubernetes pods
- Security scanning with SonarQube and OWASP ZAP
- A modular action library and reusable workflow framework
- Example projects in multiple languages (.NET, Java, Python)

The intent is to model real enterprise org structures so teams can develop and
validate CI/CD pipelines before promoting them to production.

---

## Renaming the project

All names derive from `project.env` at the repo root:

```env
PROJECT_NAME=panoptes      # Image prefix, cluster name, container names, labels
PROJECT_VERSION=1.0        # Image tag
GITHUB_ORG=vega-star       # GitHub org for ARC config URL and self-hosted runner
```

After changing `PROJECT_NAME`:
1. `make build arc-runner-build` — rebuild Docker images
2. `make apply` — re-provision kind cluster
3. `make arc-apply` — re-deploy ARC
4. Update `local.env` manually: `KUBERNETES_IMAGE_REPOSITORY` and `KUBERNETES_CLUSTER_NAME`

---

## Repository layout

```
panoptes/
├── project.env                    ← central project identity (name, version, org)
├── local.env                      ← Act environment variables (loaded via --env-file)
├── Makefile                       ← all operational targets (entry point for everything)
├── docker-compose.yml             ← local services: SonarQube, ArgoCD, ZAP, runner images
│
├── .act/
│   ├── .actrc                     ← Act config (runner image, secrets, network, artifact path)
│   └── local-matrix-build.yml    ← local monorepo matrix workflow
│
├── automation/
│   ├── speckit.project.md         ← this file — project overview
│   ├── scripts/
│   │   ├── setup.sh               ← install tools, provision cluster, bootstrap ARC
│   │   └── clean.sh               ← teardown services, cluster, ARC, caches
│   ├── env/
│   │   └── pkglist                ← canonical host tool manifest (versions + required flags)
│   └── speckits/                  ← operational reference guides
│       ├── speckit.managing_arc.md
│       ├── speckit.infrastructure.md
│       ├── speckit.new_project.md
│       └── speckit.scripts.md
│
├── infrastructure/
│   ├── clusters/local/            ← Terraform: kind cluster provisioning
│   ├── arc/                       ← Terraform: Actions Runner Controller (local + enterprise)
│   ├── self-host/                 ← Static Docker runner (no Kubernetes; PAT-based)
│   └── images/                    ← Dockerfiles for all locally-built images
│
├── organizations/
│   ├── Local-Actions/             ← Composite actions (one action = one concern)
│   ├── Local-Core/
│   │   ├── reusable-callers/      ← Canonical caller workflow templates (source of truth)
│   │   ├── reusable-workflows/    ← Shared reusable CI/CD workflows
│   │   └── example-*/             ← Example projects (dotnet, java, medium, python)
│   └── Local-Automation/
│       └── manage-repos/          ← Terraform-backed repository provisioning
│
└── .github/
    ├── agents/                    ← AI agent definitions for this repo
    └── workflows/                 ← Monorepo CI orchestration workflows
```

---

## Getting started (new developer)

```sh
# 1. Clone and enter the repo
git clone https://github.com/vega-star/panoptes
cd panoptes

# 2. Full environment bootstrap
make setup
# Installs: kind, kubectl, terraform, helm, go, act
# Builds runner images, starts SonarQube + ZAP
# Provisions kind cluster, builds + loads ARC runner image
# Prompts if ARC credentials (secrets.tfvars) are missing

# 3. Validate
make status            # cluster nodes + Helm releases
make list              # list available Act workflows

# 4. Run a sample workflow
make dotnet            # .NET CI pipeline via Act
make python            # Python CI pipeline via Act

# 5. Deploy ARC (after filling credentials)
#    See: automation/speckits/speckit.managing_arc.md
make arc-setup         # charts + images + terraform apply
make arc-validate      # credentials + listener health
```

---

## Key configuration files

| File | Purpose | Loaded by |
|---|---|---|
| `project.env` | Project name, version, org | Makefile (`-include`), setup.sh (`source`) |
| `local.env` | CI environment vars (KUBERNETES_*, etc.) | Act (`--env-file`) |
| `.act/.actrc` | Runner image, secrets file, network, artifact path | Act (`--config`) |
| `.credentials/secrets.env` | Secrets for Act workflows | Act (`--secret-file`) |
| `infrastructure/arc/local/local.tfvars` | ARC config (org URL, runner pools) | Terraform |
| `infrastructure/arc/local/secrets.tfvars` | ARC credentials (gitignored) | Terraform |
| `infrastructure/clusters/local/.tfvars` | Kind cluster Terraform vars | Terraform |

---

## Two runner strategies

| | Act (`make dotnet`, `make matrix`) | ARC (`make arc-*`) |
|---|---|---|
| Trigger | Local Makefile invocation | Real GitHub Actions dispatch via `github.com` |
| Runner | Docker container (general-runner image) | Kubernetes pod (arc-runner image) |
| Use case | Local simulation, fast iteration | Testing real dispatches, enterprise preview |
| Config | `.act/.actrc`, `local.env` | `infrastructure/arc/local/local.tfvars` |
| Credentials | `.credentials/secrets.env` | `infrastructure/arc/local/secrets.tfvars` |

Both strategies coexist. Use Act for daily development; use ARC when you need to
validate the pipeline against GitHub's actual execution environment.

---

## Make target reference

### Bootstrap / lifecycle

| Target | Description |
|---|---|
| `make setup` | Full environment bootstrap (installs tools, provisions cluster, bootstraps ARC) |
| `make clean` | Stop services; preserve cluster, volumes, and caches |
| `make clean-all` | Full teardown — removes everything including kind cluster |

### Images

| Target | Description |
|---|---|
| `make build` | Build all Docker images via Compose |
| `make rebuild` | Rebuild all images without cache |
| `make arc-runner-build` | Build the ARC runner image |
| `make arc-runner-rebuild` | Rebuild ARC runner without cache |

### Act workflows

| Target | Description |
|---|---|
| `make list` | List all jobs from the matrix workflow |
| `make matrix` | Run full monorepo CI matrix |
| `make dotnet` / `make python` / `make java` | Run single-language workflow |
| `make dotnet-dry` / etc. | Dry-run (no containers executed) |

### Cluster (kind)

| Target | Description |
|---|---|
| `make apply` | Provision / update local kind cluster |
| `make destroy` | Destroy cluster infrastructure (Terraform) |
| `make status` | Cluster nodes + Helm releases |
| `make pods` | All pods across all namespaces |
| `make services` | Services in the project namespace |
| `make cluster-delete` | Direct `kind delete cluster` |

### ARC

| Target | Description |
|---|---|
| `make arc-setup` | Full ARC bootstrap: charts + images + apply |
| `make arc-apply` | Deploy / re-apply ARC |
| `make arc-destroy` | Remove ARC Helm releases |
| `make arc-status` | Controller + runner pod summary |
| `make arc-validate` | Credentials + listener health check |
| `make arc-debug` | Full diagnostic snapshot |

### Self-hosted runner (Docker, no k8s)

| Target | Description |
|---|---|
| `make runner-build` | Build the static self-hosted runner image |
| `make runner-start RUNNER_TOKEN=<tok>` | Register and start the runner container |
| `make runner-stop` | Stop and deregister |
| `make runner-logs` | Tail container logs |

### Caller workflow sync

| Target | Description |
|---|---|
| `make self-update` | Sync canonical callers into all example projects |
| `make self-update-dotnet` / `-java` / `-python` / etc. | Sync into a specific project |

---

## Speckit index

| Speckit | Path | When to use |
|---|---|---|
| **Project management** | `automation/speckit.project.md` | This file — project overview and orientation |
| **ARC management** | `automation/speckits/speckit.managing_arc.md` | Operating ARC, credentials, post-restart recovery |
| **Infrastructure** | `automation/speckits/speckit.infrastructure.md` | Adding a new Terraform module |
| **New project** | `automation/speckits/speckit.new_project.md` | Onboarding a new example project |
| **Scripts** | `automation/speckits/speckit.scripts.md` | Modifying setup.sh or clean.sh |
| **Actions** | `organizations/Local-Actions/speckit.actions.md` | Adding/modifying composite actions |
| **Callers** | `organizations/Local-Core/reusable-callers/speckit.callers.md` | Caller template conventions |
| **ARC module** | `infrastructure/arc/speckit.arc.md` | ARC Terraform module internals |
| **Self-host runner** | `infrastructure/self-host/speckit.runner.md` | Docker runner setup |

---

## Pipeline architecture

```
Caller workflow (.github/workflows/local-deploy-dev.yml in each example project)
  │  triggered by Act (local) or GitHub Actions dispatch
  │  loads repo.env vars via --var-file
  └─▶ Reusable CI workflow (organizations/Local-Core/reusable-workflows/local-ci.yml)
        │  routes by LANGUAGE input
        └─▶ Composite action (organizations/Local-Actions/build-<lang>/action.yml)
              │  build + test + upload artifact
              └─▶ Reusable CD workflow (local-cd.yml)
                    ├─▶ deploy-via-helm  — Helm chart deploy to kind cluster
                    └─▶ owasp-pen-test  — ZAP baseline scan
```

Callers are **copies** of canonical templates distributed by `self-update-local`.
They are never edited directly — change the canonical template in
`organizations/Local-Core/reusable-callers/` and run `make self-update`.

---

## Security scanning

| Tool | Service | Trigger |
|---|---|---|
| SonarQube | `http://localhost:9000` | `sonarqube-ql` action inside CI workflow |
| OWASP ZAP | `http://localhost:8090` | `owasp-pen-test` action inside CD workflow |
| Snyk SAST | cloud | `snyk-sast` / `snyk-sca` actions |

Both SonarQube and ZAP run as Docker Compose services started by `make setup`.
The CI/CD actions connect to these services by service name over the `local`
Docker network.

---

## Adding an example project

Follow `automation/speckits/speckit.new_project.md`. Summary:

1. Create `organizations/Local-Core/example-<name>/` with source, tests, `repo.env`
2. Set `PROJECT_DIR=organizations/Local-Core/example-<name>` in `repo.env`
3. Run `make self-update-<name>` to distribute canonical callers
4. Add Makefile targets for `make <name>`, `make <name>-dry`, `make self-update-<name>`
5. Wire into matrix workflow if applicable
