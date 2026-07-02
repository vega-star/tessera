ACT ?= act
DOCKER ?= docker
COMPOSE ?= docker compose
COMPOSE_FILE ?= docker-compose.yml
SHELL := /bin/bash

RUNNER_IMAGE ?= panoptes/general-runner:1.0

ARC_RUNNER_IMAGE  ?= panoptes/arc-runner:1.0
ARC_RUNNER_DOCKERFILE ?= infrastructure/images/arc_runner.dockerfile

# Self-hosted runner
RUNNER_IMAGE_SH   ?= panoptes/self-hosted-runner:1.0
RUNNER_DOCKERFILE ?= infrastructure/runners/self-host/runner.dockerfile
RUNNER_VERSION    ?= 2.334.0
RUNNER_SHA256     ?= 048024cd2c848eb6f14d5646d56c13a4def2ae7ee3ad12122bee960c56f3d271
RUNNER_CONTAINER  ?= panoptes-runner
GITHUB_URL        ?= https://github.com/vega-star/panoptes
RUNNER_NAME       ?= panoptes-local
RUNNER_LABELS     ?= self-hosted,linux,panoptes

MATRIX_WORKFLOW ?= .github/workflows/matrix-build/action.yml
DOTNET_WORKFLOW ?= projects/dotnet/.github/workflows/local-deploy-dev.yml
PYTHON_WORKFLOW ?= projects/python/.github/workflows/local-deploy-dev.yml
JAVA_WORKFLOW   ?= projects/java/.github/workflows/local-deploy-dev.yml
LOCAL_INFRA_DIR ?= infrastructure/clusters/local
LOCAL_INFRA_MAKEFILE ?= local.mk

# ARC (Actions Runner Controller)
ARC_DIR ?= infrastructure/runners/arc
ARC_MAKEFILE ?= arc.mk

.PHONY: help build rebuild image-shell image-remove \
	sonar-start sonar-stop sonar-status sonar-logs \
	runner-build runner-rebuild runner-start runner-stop runner-logs runner-status runner-shell \
	list matrix matrix-dry matrix-artifacts \
	dotnet dotnet-dry python python-dry java java-dry java-medium \
	self-update self-update-dotnet self-update-java self-update-java-medium self-update-python \
	init workspace plan apply destroy output status pods services cluster-delete \
	arc-local-init arc-local-plan arc-local-apply arc-local-destroy arc-local-output \
	arc-local-status arc-local-runners arc-local-logs arc-local-pull-charts arc-local-check-cluster \
	arc-local-setup arc-local-load-images arc-local-events arc-local-debug arc-local-validate \
	arc-init arc-plan arc-apply arc-destroy arc-output arc-pull-charts \
	arc-status arc-runners arc-logs arc-events arc-debug arc-validate \
	arc-runner-build arc-runner-rebuild \
	clean clean-all setup

help:
	@echo "Panoptes local CI helpers"
	@echo ""
	@echo "Image targets"
	@echo "  make build                Build all images via Compose"
	@echo "  make rebuild              Rebuild all images without cache"
	@echo "  make arc-runner-build     Build the ARC runner image (panoptes/arc-runner:1.0)"
	@echo "  make arc-runner-rebuild   Rebuild the ARC runner image without cache"
	@echo "  make image-shell          Open a shell in the runner image"
	@echo "  make image-remove         Remove runner image from local Docker"
	@echo ""
	@echo "SonarQube targets"
	@echo "  make sonar-start          Start SonarQube and wait until healthy"
	@echo "  make sonar-stop           Stop SonarQube (preserves volumes)"
	@echo "  make sonar-status         Show SonarQube container status"
	@echo "  make sonar-logs           Tail SonarQube container logs"
	@echo ""
	@echo "Self-hosted runner targets"
	@echo "  make runner-build       Build the self-hosted runner image (requires panoptes/general-runner:1.0)"
	@echo "  make runner-rebuild     Rebuild the self-hosted runner image without cache"
	@echo "  make runner-start       Register and start the runner (requires RUNNER_TOKEN=<token>)"
	@echo "                          GITHUB_URL controls scope: org URL → org token, repo URL → repo token"
	@echo "  make runner-stop        Stop and deregister the runner container"
	@echo "  make runner-logs        Tail runner container logs"
	@echo "  make runner-status      Show runner container status"
	@echo "  make runner-shell       Open a shell inside the running runner container"
	@echo ""
	@echo "Act targets"
	@echo "  make list             List jobs from matrix workflow"
	@echo "  make matrix           Run full CI matrix workflow"
	@echo "  make matrix-dry       Dry-run full CI matrix workflow"
	@echo "  make matrix-artifacts Run matrix and save artifacts to $(ARTIFACT_DIR)"
	@echo "  make dotnet           Run dotnet workflow"
	@echo "  make dotnet-dry       Dry-run dotnet workflow"
	@echo "  make python           Run python workflow"
	@echo "  make python-dry       Dry-run python workflow"
	@echo "  make java             Run java workflow"
	@echo "  make java-dry         Dry-run java workflow"
	@echo ""
	@echo "Self-update targets"
	@echo "  make self-update                Sync caller workflows in all projects (sequential)"
	@echo "  make self-update-dotnet         Sync caller workflows in projects/dotnet"
	@echo "  make self-update-java           Sync caller workflows in projects/java"
	@echo "  make self-update-java-medium    Sync caller workflows in projects/java-medium"
	@echo "  make self-update-python         Sync caller workflows in projects/python"
	@echo ""
	@echo "Local infrastructure targets"
	@echo "  make init             Initialize local Terraform"
	@echo "  make workspace        Create/select Terraform workspace"
	@echo "  make plan             Plan local infrastructure"
	@echo "  make apply            Apply local infrastructure"
	@echo "  make destroy          Destroy local infrastructure"
	@echo "  make output           Show local Terraform outputs"
	@echo "  make status           Show local cluster nodes and Helm releases"
	@echo "  make pods             Show local cluster pods"
	@echo "  make services         Show local panoptes services"
	@echo "  make cluster-delete   Delete local kind cluster"
	@echo ""
	@echo "ARC targets (Actions Runner Controller — MODE=local|enterprise)"
	@echo "  Quick start (local):  cp infrastructure/runners/arc/secrets.tfvars.example \\"
	@echo "                          infrastructure/runners/arc/secrets.tfvars"
	@echo "                        make arc-local-setup"
	@echo "  Quick start (ent):    cp enterprise.tfvars.example enterprise.tfvars && make arc-apply MODE=enterprise"
	@echo "  make arc-local-setup            Full bootstrap: charts + images + apply (local)"
	@echo "  make arc-local-pull-charts      Download ARC chart tarballs"
	@echo "  make arc-local-load-images      Pre-load controller image into kind"
	@echo "  make arc-local-check-cluster    Verify kind cluster is reachable"
	@echo "  make arc-local-init             terraform init (local)"
	@echo "  make arc-local-plan             terraform plan (local)"
	@echo "  make arc-local-apply            Deploy ARC onto the local kind cluster"
	@echo "  make arc-local-destroy          Remove ARC from the local cluster"
	@echo "  make arc-local-output           Show Terraform outputs"
	@echo "  Observability (local)"
	@echo "  make arc-local-debug           Full snapshot: releases + pods + events"
	@echo "  make arc-local-events          Kubelet events (use when pod is not running)"
	@echo "  make arc-local-status          Helm release status + pod summary"
	@echo "  make arc-local-runners         Show runner pods"
	@echo "  make arc-local-logs            Tail controller logs (running pod only)"  @echo "  make arc-local-validate        Validate GitHub App auth, scale set, and listener health"
	@echo "  Enterprise targets (MODE=enterprise is the default for bare arc-* targets):"
	@echo "  make arc-apply                  Deploy ARC onto the target Kubernetes cluster"
	@echo "  make arc-destroy                Remove ARC from the target cluster"
	@echo "  make arc-status                 Helm releases + controller pods"
	@echo "  make arc-runners                Show runner pods"
	@echo "  make arc-logs                   Tail controller logs"
	@echo "  make arc-events                 Events in ARC namespace"
	@echo "  make arc-debug                  Full snapshot: releases + pods + events"
	@echo "  make arc-validate               Credentials, controller logs, scale set status"
	@echo "  make arc-output                 Show Terraform outputs"
	@echo ""
	@echo "Utility"
	@echo "  make setup              Install all host prerequisites and start services"
	@echo "  make clean              Stop services, remove containers, artifacts, chart tarballs"
	@echo "                         Add FORCE=1 to skip confirmation prompt"
	@echo "  make clean-all          Same as clean + Docker volumes and build cache"

# - Wrappers to call into sub-Makefiles for local modules.
init workspace plan apply destroy output status pods services cluster-delete:
	$(MAKE) -C $(LOCAL_INFRA_DIR) -f $(LOCAL_INFRA_MAKEFILE) $@

arc-local-init arc-local-plan arc-local-apply arc-local-destroy arc-local-output arc-local-status arc-local-runners arc-local-logs arc-local-pull-charts arc-local-check-cluster arc-local-setup arc-local-load-images arc-local-events arc-local-debug arc-local-validate:
	$(MAKE) -C $(ARC_DIR) -f $(ARC_MAKEFILE) $(patsubst arc-local-%,arc-%,$@) MODE=local

arc-init arc-plan arc-apply arc-destroy arc-output arc-pull-charts \
arc-status arc-runners arc-logs arc-events arc-debug arc-validate:
	$(MAKE) -C $(ARC_DIR) -f $(ARC_MAKEFILE) $@ MODE=enterprise

# - Root-level commands
build:
	$(COMPOSE) -f $(COMPOSE_FILE) --profile build build

rebuild:
	$(COMPOSE) -f $(COMPOSE_FILE) --profile build build --no-cache

image-shell:
	$(DOCKER) run --rm -it $(RUNNER_IMAGE) bash

image-remove:
	$(DOCKER) rmi $(RUNNER_IMAGE)

arc-runner-build:
	$(DOCKER) build -t $(ARC_RUNNER_IMAGE) -f $(ARC_RUNNER_DOCKERFILE) .

arc-runner-rebuild:
	$(DOCKER) build --no-cache -t $(ARC_RUNNER_IMAGE) -f $(ARC_RUNNER_DOCKERFILE) .
runner-build: build
	$(DOCKER) build \
	  --build-arg BASE_IMAGE=$(RUNNER_IMAGE) \
	  --build-arg RUNNER_VERSION=$(RUNNER_VERSION) \
	  --build-arg RUNNER_SHA256=$(RUNNER_SHA256) \
	  -t $(RUNNER_IMAGE_SH) \
	  -f $(RUNNER_DOCKERFILE) \
	  infrastructure/runners/self-host

runner-rebuild: build
	$(DOCKER) build --no-cache \
	  --build-arg BASE_IMAGE=$(RUNNER_IMAGE) \
	  --build-arg RUNNER_VERSION=$(RUNNER_VERSION) \
	  --build-arg RUNNER_SHA256=$(RUNNER_SHA256) \
	  -t $(RUNNER_IMAGE_SH) \
	  -f $(RUNNER_DOCKERFILE) \
	  infrastructure/runners/self-host

runner-start:
	@[ -n "$(RUNNER_TOKEN)" ] || { \
	  echo "ERROR: RUNNER_TOKEN is not set."; \
	  echo "  Get one from: GitHub → repo Settings → Actions → Runners → New self-hosted runner"; \
	  echo "  Then run: make runner-start RUNNER_TOKEN=<token>"; \
	  exit 1; }
	$(DOCKER) network create local 2>/dev/null || true
	$(DOCKER) run -d \
	  --name $(RUNNER_CONTAINER) \
	  --network local \
	  --restart unless-stopped \
	  -v /var/run/docker.sock:/var/run/docker.sock \
	  -e GITHUB_URL=$(GITHUB_URL) \
	  -e RUNNER_TOKEN=$(RUNNER_TOKEN) \
	  -e RUNNER_NAME=$(RUNNER_NAME) \
	  -e RUNNER_LABELS=$(RUNNER_LABELS) \
	  $(RUNNER_IMAGE_SH)
	@echo "Runner started. Tail logs: make runner-logs"

runner-stop:
	$(DOCKER) stop $(RUNNER_CONTAINER) 2>/dev/null || true
	$(DOCKER) rm   $(RUNNER_CONTAINER) 2>/dev/null || true

runner-logs:
	$(DOCKER) logs -f $(RUNNER_CONTAINER)

runner-status:
	$(DOCKER) ps --filter name=$(RUNNER_CONTAINER) --format 'table {{.Names}}\t{{.Status}}\t{{.Image}}'

runner-shell:
	$(DOCKER) exec -it $(RUNNER_CONTAINER) bash

sonar-start:
	$(COMPOSE) -f $(COMPOSE_FILE) up -d --wait sonarqube

sonar-stop:
	$(COMPOSE) -f $(COMPOSE_FILE) stop sonarqube

sonar-status:
	$(COMPOSE) -f $(COMPOSE_FILE) ps sonarqube

sonar-logs:
	$(COMPOSE) -f $(COMPOSE_FILE) logs -f sonarqube

list:
	$(ACT) -W $(MATRIX_WORKFLOW) -l

matrix:
	$(ACT) workflow_dispatch -W $(MATRIX_WORKFLOW)

matrix-dry:
	$(ACT) workflow_dispatch -W $(MATRIX_WORKFLOW) -n

matrix-artifacts: matrix

dotnet:
	$(ACT) workflow_dispatch -W $(DOTNET_WORKFLOW) --var-file projects/dotnet/repo.env

dotnet-dry:
	$(ACT) workflow_dispatch -W $(DOTNET_WORKFLOW) --var-file projects/dotnet/repo.env -n

python:
	$(ACT) workflow_dispatch -W $(PYTHON_WORKFLOW) --var-file projects/python/repo.env

python-dry:
	$(ACT) workflow_dispatch -W $(PYTHON_WORKFLOW) --var-file projects/python/repo.env -n

java:
	$(ACT) workflow_dispatch -W $(JAVA_WORKFLOW) --var-file projects/java/repo.env

java-medium:
	$(ACT) workflow_dispatch -W projects/java-medium/.github/workflows/local-deploy-dev.yml --var-file projects/java-medium/repo.env

java-dry:
	$(ACT) workflow_dispatch -W $(JAVA_WORKFLOW) --var-file projects/java/repo.env -n

CALLERS_SOURCE ?= organizations/Local-Core/reusable-callers/.github/workflows

# Sync callers from the canonical source into a project directory.
# Uses the same logic as the "self-update" workflow.
# Usage: $(call sync-callers,projects/<project>)
define sync-callers
	@PROJECT_DIR=$(1); \
	SOURCE=$(CALLERS_SOURCE); \
	UPDATED=0; \
	for src in $$SOURCE/*.yml; do \
	  caller=$$(basename $$src); \
	  dst=$$PROJECT_DIR/.github/workflows/$$caller; \
	  if [ ! -f "$$dst" ] || ! cmp -s "$$src" "$$dst"; then \
	    cp "$$src" "$$dst"; \
	    echo "  updated: $$dst"; \
	    UPDATED=$$((UPDATED+1)); \
	  fi; \
	done; \
	if [ $$UPDATED -eq 0 ]; then echo "  $(1): all callers up to date"; fi
endef

self-update-dotnet:
	@echo "Syncing callers → projects/dotnet"
	$(call sync-callers,projects/dotnet)

self-update-java:
	@echo "Syncing callers → projects/java"
	$(call sync-callers,projects/java)

self-update-java-medium:
	@echo "Syncing callers → projects/java-medium"
	$(call sync-callers,projects/java-medium)

self-update-python:
	@echo "Syncing callers → projects/python"
	$(call sync-callers,projects/python)

self-update: self-update-dotnet self-update-java self-update-java-medium self-update-python

setup:
	bash automation/scripts/setup.sh

clean:
	bash automation/scripts/clean.sh --no-volumes --no-cache --no-cluster $(if $(FORCE),--force,)

clean-all:
	bash automation/scripts/clean.sh $(if $(FORCE),--force,)
