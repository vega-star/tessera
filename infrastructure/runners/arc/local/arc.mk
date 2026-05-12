.PHONY: help arc-init arc-plan arc-apply arc-destroy arc-output arc-status arc-runners arc-logs \
        arc-pull-charts _arc-check-token

TF                ?= terraform
TFVARS            ?= .tfvars
WORKSPACE         ?= default
CLUSTER_NAME      ?= panoptes-local
KUBE_CONTEXT      ?= kind-$(CLUSTER_NAME)
KUBECONFIG        ?= $(abspath ../../../clusters/local/.kube/config)

ARC_NAMESPACE     ?= arc-systems
RUNNERS_NAMESPACE ?= arc-runners

# ── Chart pre-pull settings ───────────────────────────────────────────────────
# ARC charts are published on ghcr.io. The ghcr CDN (pkg-containers.githubusercontent.com)
# can reset TLS connections mid-download. Pre-pulling to local tarballs avoids
# the CDN entirely during terraform apply, and retrying handles intermittent resets.
#
# Tarballs are written to $(CHARTS_DIR); add that directory to .gitignore.
# They are reused on every subsequent arc-apply — helm pull is skipped if the
# .tgz already exists on disk (Make file target semantics).
ARC_VERSION         ?= 0.9.3
CHARTS_DIR          ?= $(CURDIR)/charts
GITHUB_TOKEN        ?= $(TF_VAR_github_token)
MAX_PULL_RETRIES    ?= 5
PULL_RETRY_DELAY    ?= 4

CONTROLLER_CHART    := $(CHARTS_DIR)/gha-runner-scale-set-controller-$(ARC_VERSION).tgz
RUNNER_CHART        := $(CHARTS_DIR)/gha-runner-scale-set-$(ARC_VERSION).tgz

help:
	@echo "Local ARC (Actions Runner Controller) targets"
	@echo ""
	@echo "  Prerequisite: the kind cluster must be running  (make apply from the repo root)."
	@echo "  Prerequisite: export TF_VAR_github_token=<PAT> before any arc-* target."
	@echo ""
	@echo "  make arc-pull-charts  Pre-pull ARC Helm chart tarballs (done automatically by arc-apply)"
	@echo "  make arc-init         Initialize Terraform providers"
	@echo "  make arc-plan         Show the Terraform plan"
	@echo "  make arc-apply        Deploy ARC controller + runner scale set onto the local cluster"
	@echo "  make arc-destroy      Remove ARC from the local cluster"
	@echo "  make arc-output       Show Terraform outputs (includes runs-on label)"
	@echo "  make arc-status       Show ARC controller and runner set Helm releases"
	@echo "  make arc-runners      Show runner pods"
	@echo "  make arc-logs         Tail ARC controller logs"

_arc-check-token:
	@[ -n "$(GITHUB_TOKEN)" ] || { \
	  echo "ERROR: GITHUB_TOKEN / TF_VAR_github_token is not set."; \
	  echo "  Export it first:  export TF_VAR_github_token=<PAT>"; \
	  exit 1; }

# File targets: Make skips the recipe if the .tgz already exists.
$(CONTROLLER_CHART): _arc-check-token
	@mkdir -p $(CHARTS_DIR)
	@echo "[arc] Pulling gha-runner-scale-set-controller $(ARC_VERSION) (up to $(MAX_PULL_RETRIES) attempts)..."
	@n=1; while [ $$n -le $(MAX_PULL_RETRIES) ]; do \
	  helm pull oci://ghcr.io/actions/actions-runner-controller-charts/gha-runner-scale-set-controller \
	    --version $(ARC_VERSION) \
	    --destination $(CHARTS_DIR) \
	    --username token \
	    --password $(GITHUB_TOKEN) 2>&1 \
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
	    --password $(GITHUB_TOKEN) 2>&1 \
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

# destroy does not need charts — Terraform only calls helm uninstall.
arc-destroy: arc-init
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) destroy -auto-approve -var-file=$(TFVARS)

arc-output:
	$(TF) output

arc-status:
	helm --kubeconfig $(KUBECONFIG) --kube-context $(KUBE_CONTEXT) list -n $(ARC_NAMESPACE)
	helm --kubeconfig $(KUBECONFIG) --kube-context $(KUBE_CONTEXT) list -n $(RUNNERS_NAMESPACE)

arc-runners:
	kubectl --kubeconfig $(KUBECONFIG) --context $(KUBE_CONTEXT) get pods -n $(RUNNERS_NAMESPACE)

arc-logs:
	kubectl --kubeconfig $(KUBECONFIG) --context $(KUBE_CONTEXT) \
	  -n $(ARC_NAMESPACE) logs -l app.kubernetes.io/name=gha-runner-scale-set-controller -f
