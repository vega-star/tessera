SHELL := /bin/bash

RUNNER_IMAGE ?= panoptes/general-runner:1.0
RUNNER_DOCKERFILE ?= Dockerfile

ACT ?= act
DOCKER ?= docker

MATRIX_WORKFLOW ?= .github/workflows/test-matrix.yml
DOTNET_WORKFLOW ?= projects/dotnet/workflows/caller.yml
PYTHON_WORKFLOW ?= projects/python/workflows/caller.yml
JAVA_WORKFLOW ?= projects/java/workflows/caller.yml

ARTIFACT_DIR ?= .outputs

# Flags shared by every act run that executes real workflow steps.
# --artifact-server-path is required so act starts its local HTTP artifact
# server and injects ACTIONS_RUNTIME_TOKEN into the runner container.
ACT_FLAGS ?= --artifact-server-path $(ARTIFACT_DIR)

.PHONY: help image-build image-rebuild image-shell image-remove \
	list matrix matrix-dry matrix-artifacts \
	dotnet dotnet-dry python python-dry java java-dry \
	clean

help:
	@echo "Panoptes local CI helpers"
	@echo ""
	@echo "Image targets"
	@echo "  make image-build          Build runner image ($(RUNNER_IMAGE))"
	@echo "  make image-rebuild        Rebuild runner image without cache"
	@echo "  make image-shell          Open a shell in runner image"
	@echo "  make image-remove         Remove runner image from local Docker"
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

image-build:
	$(DOCKER) build -t $(RUNNER_IMAGE) -f $(RUNNER_DOCKERFILE) .

image-rebuild:
	$(DOCKER) build --pull --no-cache -t $(RUNNER_IMAGE) -f $(RUNNER_DOCKERFILE) .

image-shell:
	$(DOCKER) run --rm -it $(RUNNER_IMAGE) bash

image-remove:
	$(DOCKER) rmi $(RUNNER_IMAGE)

list:
	$(ACT) -W $(MATRIX_WORKFLOW) -l

matrix:
	mkdir -p $(ARTIFACT_DIR)
	$(ACT) push -W $(MATRIX_WORKFLOW) $(ACT_FLAGS)

matrix-dry:
	$(ACT) push -W $(MATRIX_WORKFLOW) -n

matrix-artifacts: matrix

dotnet:
	mkdir -p $(ARTIFACT_DIR)
	$(ACT) push -W $(DOTNET_WORKFLOW) $(ACT_FLAGS)

dotnet-dry:
	$(ACT) push -W $(DOTNET_WORKFLOW) -n

python:
	mkdir -p $(ARTIFACT_DIR)
	$(ACT) push -W $(PYTHON_WORKFLOW) $(ACT_FLAGS)

python-dry:
	$(ACT) push -W $(PYTHON_WORKFLOW) -n

java:
	mkdir -p $(ARTIFACT_DIR)
	$(ACT) push -W $(JAVA_WORKFLOW) $(ACT_FLAGS)

java-dry:
	$(ACT) push -W $(JAVA_WORKFLOW) -n

clean:
	rm -rf $(ARTIFACT_DIR)
