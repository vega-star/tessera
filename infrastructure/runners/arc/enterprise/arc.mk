.PHONY: help arc-init arc-plan arc-apply arc-destroy arc-output arc-pull-charts _arc-check-token

TF                ?= terraform
TFVARS            ?= .tfvars
WORKSPACE         ?= default

# ── Chart pre-pull settings ───────────────────────────────────────────────────
ARC_VERSION         ?= 0.9.3
CHARTS_DIR          ?= $(CURDIR)/charts
# For PAT auth:  export TF_VAR_ghcr_token=<PAT with read:packages>
# For App auth:  TF_VAR_ghcr_token still needed for chart pulls;
#                app creds only apply to runner registration.
GHCR_TOKEN          ?= $(TF_VAR_ghcr_token)
MAX_PULL_RETRIES    ?= 5
PULL_RETRY_DELAY    ?= 4

CONTROLLER_CHART    := $(CHARTS_DIR)/gha-runner-scale-set-controller-$(ARC_VERSION).tgz
RUNNER_CHART        := $(CHARTS_DIR)/gha-runner-scale-set-$(ARC_VERSION).tgz

help:
	@echo "Enterprise ARC (Actions Runner Controller) targets"
	@echo ""
	@echo "  Prerequisite: kubectl must be configured for the target cluster."
	@echo "  Prerequisite: export TF_VAR_ghcr_token=<PAT>  (read:packages scope, always required)"
	@echo "                export TF_VAR_github_token=<PAT> (if auth_type = pat)"
	@echo "             or export TF_VAR_github_app_* vars  (if auth_type = app)"
	@echo "  See INSTRUCTIONS.md for full setup details."
	@echo ""
	@echo "  make arc-pull-charts  Pre-pull ARC Helm chart tarballs (done automatically by arc-apply)"
	@echo "  make arc-init         Initialize Terraform providers"
	@echo "  make arc-plan         Show the Terraform plan"
	@echo "  make arc-apply        Deploy ARC controller + runner scale set"
	@echo "  make arc-destroy      Remove ARC from the cluster"
	@echo "  make arc-output       Show Terraform outputs (includes runs-on label)"

_arc-check-token:
	@[ -n "$(GHCR_TOKEN)" ] || { \
	  echo "ERROR: GHCR_TOKEN / TF_VAR_ghcr_token is not set."; \
	  echo "  Export it first:  export TF_VAR_ghcr_token=<PAT with read:packages>"; \
	  exit 1; }

$(CONTROLLER_CHART): _arc-check-token
	@mkdir -p $(CHARTS_DIR)
	@echo "[arc] Pulling gha-runner-scale-set-controller $(ARC_VERSION) (up to $(MAX_PULL_RETRIES) attempts)..."
	@n=1; while [ $$n -le $(MAX_PULL_RETRIES) ]; do \
	  helm pull oci://ghcr.io/actions/actions-runner-controller-charts/gha-runner-scale-set-controller \
	    --version $(ARC_VERSION) \
	    --destination $(CHARTS_DIR) \
	    --username token \
	    --password $(GHCR_TOKEN) 2>&1 \
	  && break; \
	  echo "[arc] Attempt $$n/$(MAX_PULL_RETRIES) failed, retrying in $(PULL_RETRY_DELAY)s..."; \
	  sleep $(PULL_RETRY_DELAY); \
	  n=$$((n + 1)); \
	done
	@[ -f $(CONTROLLER_CHART) ] || { \
	  echo "[arc] ERROR: controller chart could not be pulled after $(MAX_PULL_RETRIES) attempts."; exit 1; }
	@echo "[arc] Controller chart ready: $(CONTROLLER_CHART)"

$(RUNNER_CHART): _arc-check-token
	@mkdir -p $(CHARTS_DIR)
	@echo "[arc] Pulling gha-runner-scale-set $(ARC_VERSION) (up to $(MAX_PULL_RETRIES) attempts)..."
	@n=1; while [ $$n -le $(MAX_PULL_RETRIES) ]; do \
	  helm pull oci://ghcr.io/actions/actions-runner-controller-charts/gha-runner-scale-set \
	    --version $(ARC_VERSION) \
	    --destination $(CHARTS_DIR) \
	    --username token \
	    --password $(GHCR_TOKEN) 2>&1 \
	  && break; \
	  echo "[arc] Attempt $$n/$(MAX_PULL_RETRIES) failed, retrying in $(PULL_RETRY_DELAY)s..."; \
	  sleep $(PULL_RETRY_DELAY); \
	  n=$$((n + 1)); \
	done
	@[ -f $(RUNNER_CHART) ] || { \
	  echo "[arc] ERROR: runner chart could not be pulled after $(MAX_PULL_RETRIES) attempts."; exit 1; }
	@echo "[arc] Runner chart ready: $(RUNNER_CHART)"

arc-pull-charts: $(CONTROLLER_CHART) $(RUNNER_CHART)
	@echo "[arc] Both charts are ready."

arc-init:
	$(TF) init -input=false

arc-plan: arc-init arc-pull-charts
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) plan -var-file=$(TFVARS)

arc-apply: arc-init arc-pull-charts
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) apply -auto-approve -var-file=$(TFVARS)

arc-destroy: arc-init
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) destroy -auto-approve -var-file=$(TFVARS)

arc-output:
	$(TF) output
