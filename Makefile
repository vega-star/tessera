ACT ?= act
DOCKER ?= docker
COMPOSE ?= docker compose
COMPOSE_FILE ?= infrastructure/docker-compose.yml
SHELL := /bin/bash

RUNNER_IMAGE ?= panoptes/general-runner:1.0

MATRIX_WORKFLOW ?= .github/workflows/matrix-build/action.yml
DOTNET_WORKFLOW ?= projects/dotnet/.github/workflows/caller.yml
PYTHON_WORKFLOW ?= projects/python/.github/workflows/caller.yml
JAVA_WORKFLOW ?= projects/java/.github/workflows/caller.yml

.PHONY: help build rebuild image-shell image-remove \
	sonar-start sonar-stop sonar-status sonar-logs \
	list matrix matrix-dry matrix-artifacts \
	dotnet dotnet-dry python python-dry java java-dry \
	clean

help:
	@echo "Panoptes local CI helpers"
	@echo ""
	@echo "Image targets"
	@echo "  make build                Build all images via Compose"
	@echo "  make rebuild              Rebuild all images without cache"
	@echo "  make image-shell          Open a shell in the runner image"
	@echo "  make image-remove         Remove runner image from local Docker"
	@echo ""
	@echo "SonarQube targets"
	@echo "  make sonar-start          Start SonarQube and wait until healthy"
	@echo "  make sonar-stop           Stop SonarQube (preserves volumes)"
	@echo "  make sonar-status         Show SonarQube container status"
	@echo "  make sonar-logs           Tail SonarQube container logs"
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
	@echo "Utility"
	@echo "  make clean            Remove local artifact output directory"

build:
	$(COMPOSE) -f $(COMPOSE_FILE) --profile build build

rebuild:
	$(COMPOSE) -f $(COMPOSE_FILE) --profile build build --no-cache

image-shell:
	$(DOCKER) run --rm -it $(RUNNER_IMAGE) bash

image-remove:
	$(DOCKER) rmi $(RUNNER_IMAGE)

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
	$(ACT) push -W $(DOTNET_WORKFLOW)

dotnet-dry:
	$(ACT) push -W $(DOTNET_WORKFLOW) -n

python:
	$(ACT) push -W $(PYTHON_WORKFLOW)

python-dry:
	$(ACT) push -W $(PYTHON_WORKFLOW) -n

java:
	$(ACT) push -W $(JAVA_WORKFLOW)

java-dry:
	$(ACT) push -W $(JAVA_WORKFLOW) -n

clean:
	rm -rf $(ARTIFACT_DIR)
