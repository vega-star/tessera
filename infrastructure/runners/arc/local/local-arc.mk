.PHONY: arc-local-init arc-local-plan arc-local-apply arc-local-destroy \
        arc-local-output arc-local-status arc-local-runners arc-local-logs \
        arc-local-pull-charts arc-local-load-images arc-local-check-cluster \
        _arc-local-check-token

TF                ?= terraform
TFVARS            ?= .tfvars
WORKSPACE         ?= default
CLUSTER_NAME      ?= panoptes-local
KUBE_CONTEXT      ?= kind-$(CLUSTER_NAME)
KUBECONFIG        ?= $(abspath ../../../clusters/local/.kube/config)

ARC_NAMESPACE     ?= arc-systems
RUNNERS_NAMESPACE ?= arc-runners

# ── Chart download settings ───────────────────────────────────────────────────
# Charts are fetched via the OCI Registry HTTP API instead of `helm pull`.
# The approach:
#   1. Exchange the GitHub PAT for a short-lived ghcr.io bearer token.
#   2. Fetch the OCI manifest to obtain the chart blob digest.
#   3. Request the blob from ghcr.io with --max-redirs 0 to capture the CDN
#      redirect URL without following it.
#   4. Download the CDN URL directly using --http1.1 and a browser User-Agent.
#
# Step 4 bypasses the CDN connection-reset issue: firewalls that allow browser
# downloads but block CLI tools check the User-Agent and TLS handshake; using
# HTTP/1.1 with a browser UA produces a request the CDN treats as legitimate.
#
# Tarballs land in $(CHARTS_DIR). Make treats them as file targets — if the
# .tgz already exists the download step is skipped entirely.
ARC_VERSION       ?= 0.9.3
CHARTS_DIR        ?= $(CURDIR)/charts
GITHUB_TOKEN      ?= $(TF_VAR_github_token)
MAX_PULL_RETRIES  ?= 5
PULL_RETRY_DELAY  ?= 4

# Controller image that kind nodes need pre-loaded (same tag as chart version).
CONTROLLER_IMAGE  ?= ghcr.io/actions/gha-runner-scale-set-controller:$(ARC_VERSION)

CONTROLLER_CHART  := $(CHARTS_DIR)/gha-runner-scale-set-controller-$(ARC_VERSION).tgz
RUNNER_CHART      := $(CHARTS_DIR)/gha-runner-scale-set-$(ARC_VERSION).tgz

_ARC_REGISTRY     := actions/actions-runner-controller-charts
_ARC_SRC_TAG       = gha-runner-scale-set-$(ARC_VERSION)
_ARC_CHART_MT     := application/vnd.cncf.helm.chart.content.v1.tar+gzip
_GHCR_TOKEN_URL    = https://ghcr.io/token?scope=repository:$(_ARC_REGISTRY)/$(1):pull&service=ghcr.io
_GHCR_MANIFEST_URL = https://ghcr.io/v2/$(_ARC_REGISTRY)/$(1)/manifests/$(ARC_VERSION)
_GHCR_BLOB_URL     = https://ghcr.io/v2/$(_ARC_REGISTRY)/$(1)/blobs/$(2)
_ARC_SRC_URL       = https://github.com/actions/actions-runner-controller/archive/refs/tags/$(_ARC_SRC_TAG).tar.gz

help:
	@echo "Local ARC (Actions Runner Controller) targets"
	@echo ""
	@echo "  Prerequisites:"
	@echo "    kind cluster running  →  make apply  (from repo root)"
	@echo "    export TF_VAR_github_token=<PAT with repo or manage_runners:org scope>"
	@echo ""
	@echo "  make arc-local-check-cluster    Verify the kind cluster is reachable"  @echo "  make arc-local-load-images      docker pull + kind load for ARC controller image"	@echo "  make arc-local-pull-charts      Download ARC chart tarballs (auto dependency of apply)"
	@echo "  make arc-local-init             terraform init"
	@echo "  make arc-local-plan             Download charts + terraform plan"
	@echo "  make arc-local-apply            Download charts + cluster check + terraform apply"
	@echo "  make arc-local-destroy          terraform destroy (no chart download needed)"
	@echo "  make arc-local-output           Show Terraform outputs (incl. runs-on label)"
	@echo "  make arc-local-status           List ARC Helm releases on the cluster"
	@echo "  make arc-local-runners          Show runner pods"
	@echo "  make arc-local-logs             Tail ARC controller logs"

_arc-local-check-token:
	@[ -n "$(GITHUB_TOKEN)" ] || { \
	  echo "ERROR: TF_VAR_github_token is not set."; \
	  echo "  Export it first:  export TF_VAR_github_token=<PAT>"; \
	  exit 1; }

arc-local-check-cluster:
	@echo "[arc-local] Checking kind cluster '$(CLUSTER_NAME)'..."
	@kind get clusters 2>/dev/null | grep -Fxq "$(CLUSTER_NAME)" || { \
	  echo "ERROR: kind cluster '$(CLUSTER_NAME)' is not running."; \
	  echo "  Start it first:  make apply  (from the repo root)"; \
	  exit 1; }
	@[ -f "$(KUBECONFIG)" ] || { \
	  echo "ERROR: kubeconfig not found at $(KUBECONFIG)."; \
	  echo "  Recreate it with:  make apply"; \
	  exit 1; }
	@kubectl --kubeconfig "$(KUBECONFIG)" --context "$(KUBE_CONTEXT)" \
	  get nodes -o name >/dev/null 2>&1 || { \
	  echo "ERROR: cannot reach cluster '$(CLUSTER_NAME)' via kubectl."; \
	  echo "  Check cluster health:  make status"; \
	  exit 1; }
	@echo "[arc-local] Cluster '$(CLUSTER_NAME)' is ready."

# ── Image pre-load: pull on host, inject into kind (bypasses in-cluster CDN) ────
# Method 1: docker pull + kind load docker-image (simple; works when the host
#   Docker daemon can reach ghcr.io without CDN interference).
# Method 2: OCI API with CDN browser-UA workaround → docker-save archive →
#   kind load image-archive (same technique that works for chart downloads).
# Method 3: Build from source → kind load docker-image.
#   Downloads the public GitHub source tarball (no CDN), compiles with Go,
#   builds a Docker image using gcr.io/distroless/static:nonroot, loads into
#   kind. Requires: go ≥ 1.21, docker, gcr.io accessible (Google CDN).
#   CONTROLLER_GO_SRC is the Go module path for the main binary.
arc-local-load-images:
	@echo "[arc-local] Pre-loading $(CONTROLLER_IMAGE) into kind cluster '$(CLUSTER_NAME)'..."
	@if docker pull "$(CONTROLLER_IMAGE)" 2>/dev/null; then \
	  echo "[arc-local] Method 1: docker pull succeeded — loading into kind..."; \
	  kind load docker-image "$(CONTROLLER_IMAGE)" --name "$(CLUSTER_NAME)"; \
	elif GITHUB_TOKEN="$(GITHUB_TOKEN)" KIND_CLUSTER="$(CLUSTER_NAME)" \
	    bash "$(CURDIR)/scripts/load-oci-image.sh" "$(CONTROLLER_IMAGE)" 2>/dev/null; then \
	  echo "[arc-local] Method 2: OCI download succeeded."; \
	else \
	  echo "[arc-local] Methods 1+2 failed (CDN block) — building from source..."; \
	  bash "$(CURDIR)/scripts/build-controller.sh" \
	    "$(ARC_VERSION)" "$(CLUSTER_NAME)" "$(CONTROLLER_IMAGE)"; \
	fi
	@echo "[arc-local] Controller image is ready in '$(CLUSTER_NAME)'."

# ── Chart download: OCI first, source tarball fallback ───────────────────────
# Method 1 (OCI): bearer-token exchange → manifest digest → CDN redirect URL
#   → download with HTTP/1.1 + browser UA.  Retried up to MAX_PULL_RETRIES.
# Method 2 (source): public GitHub release tarball → plain tar -czf repack.
#   No auth needed; avoids ghcr.io and its CDN entirely.
arc-local-pull-charts: _arc-local-check-token
	@mkdir -p "$(CHARTS_DIR)"
	@_c="$(CONTROLLER_CHART)"; _r="$(RUNNER_CHART)"; \
	if [ -f "$$_c" ] && [ -f "$$_r" ]; then \
	  echo "[arc-local] Charts already cached — skipping download."; exit 0; \
	fi; \
	echo "[arc-local] Pulling ARC charts v$(ARC_VERSION)..."; \
	\
	_oci_ok=1; \
	for _entry in \
	    "gha-runner-scale-set-controller:$$_c" \
	    "gha-runner-scale-set:$$_r"; do \
	  _chart=$${_entry%%:*}; _out=$${_entry##*:}; \
	  if [ -f "$$_out" ]; then echo "[arc-local]   $$_chart: cached."; continue; fi; \
	  echo "[arc-local] Method 1 — OCI: $$_chart..."; \
	  _ok=0; _n=1; \
	  while [ $$_n -le $(MAX_PULL_RETRIES) ]; do \
	    _tok=$$(curl -fsSL --http1.1 \
	      -u "token:$(GITHUB_TOKEN)" \
	      "https://ghcr.io/token?scope=repository:$(_ARC_REGISTRY)/$$_chart:pull&service=ghcr.io" \
	      | jq -r .token) \
	    && _digest=$$(curl -fsSL --http1.1 \
	      -H "Authorization: Bearer $$_tok" \
	      -H "Accept: application/vnd.oci.image.manifest.v1+json" \
	      "https://ghcr.io/v2/$(_ARC_REGISTRY)/$$_chart/manifests/$(ARC_VERSION)" \
	      | jq -r '.layers[] | select(.mediaType == "$(_ARC_CHART_MT)") | .digest') \
	    && _cdn=$$(curl -sSo /dev/null --http1.1 --max-redirs 0 \
	      -H "Authorization: Bearer $$_tok" -w '%{redirect_url}' \
	      "https://ghcr.io/v2/$(_ARC_REGISTRY)/$$_chart/blobs/$$_digest") \
	    && { \
	      if [ -n "$$_cdn" ]; then \
	        curl -fSL --http1.1 --retry 2 \
	          -A "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36" \
	          -o "$$_out" "$$_cdn"; \
	      else \
	        curl -fSL --http1.1 \
	          -H "Authorization: Bearer $$_tok" -o "$$_out" \
	          "https://ghcr.io/v2/$(_ARC_REGISTRY)/$$_chart/blobs/$$_digest"; \
	      fi; } \
	    && { _ok=1; break; } \
	    || { rm -f "$$_out"; \
	         echo "[arc-local]   Attempt $$_n/$(MAX_PULL_RETRIES) failed, retrying in $(PULL_RETRY_DELAY)s..."; \
	         sleep $(PULL_RETRY_DELAY); }; \
	    _n=$$(($$_n + 1)); \
	  done; \
	  [ $$_ok -eq 1 ] || { echo "[arc-local]   OCI exhausted for $$_chart."; _oci_ok=0; }; \
	done; \
	\
	if [ $$_oci_ok -eq 0 ] || ! [ -f "$$_c" ] || ! [ -f "$$_r" ]; then \
	  echo "[arc-local] Method 2 — source tarball (no auth required)..."; \
	  _tmpdir=$$(mktemp -d); \
	  _tag="$(_ARC_SRC_TAG)"; \
	  _src="$(_ARC_SRC_URL)"; \
	  echo "[arc-local]   Fetching $$_src ..."; \
	  curl -fSL --retry 3 "$$_src" -o "$$_tmpdir/src.tar.gz" \
	  && tar -xzf "$$_tmpdir/src.tar.gz" -C "$$_tmpdir" \
	  && _charts="$$_tmpdir/actions-runner-controller-$$_tag/charts" \
	  && { [ -f "$$_c" ] || tar -czf "$$_c" -C "$$_charts" gha-runner-scale-set-controller; } \
	  && { [ -f "$$_r" ] || tar -czf "$$_r" -C "$$_charts" gha-runner-scale-set; } \
	  && rm -rf "$$_tmpdir" \
	  || { rm -rf "$$_tmpdir"; echo "[arc-local] ERROR: source tarball fallback failed."; exit 1; }; \
	fi; \
	\
	[ -f "$$_c" ] && [ -f "$$_r" ] || { \
	  echo "[arc-local] ERROR: chart acquisition failed via all methods."; \
	  echo "  Release page (for manual download):"; \
	  echo "    https://github.com/actions/actions-runner-controller/releases/tag/$(_ARC_SRC_TAG)"; \
	  exit 1; }
	@echo "[arc-local] All charts ready."

arc-local-init:
	$(TF) init -input=false

arc-local-plan: arc-local-init arc-local-pull-charts
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) plan -var-file=$(TFVARS)

arc-local-apply: arc-local-init arc-local-pull-charts arc-local-load-images arc-local-check-cluster
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) apply -auto-approve -var-file=$(TFVARS)

# destroy does not need charts or a live cluster check — Helm uninstall only.
arc-local-destroy: arc-local-init
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) destroy -auto-approve -var-file=$(TFVARS)

arc-local-output:
	$(TF) output

arc-local-status:
	helm --kubeconfig "$(KUBECONFIG)" --kube-context "$(KUBE_CONTEXT)" list -n $(ARC_NAMESPACE)
	helm --kubeconfig "$(KUBECONFIG)" --kube-context "$(KUBE_CONTEXT)" list -n $(RUNNERS_NAMESPACE)

arc-local-runners:
	kubectl --kubeconfig "$(KUBECONFIG)" --context "$(KUBE_CONTEXT)" get pods -n $(RUNNERS_NAMESPACE)

arc-local-logs:
	kubectl --kubeconfig "$(KUBECONFIG)" --context "$(KUBE_CONTEXT)" \
	  -n $(ARC_NAMESPACE) logs -l app.kubernetes.io/name=gha-runner-scale-set-controller -f
