# ── ARC (Actions Runner Controller) — unified Makefile ────────────────────────
# Switch deployment target with:
#   MODE=local        Deploy to the local kind cluster (default)
#   MODE=enterprise   Deploy to any Kubernetes cluster via kubeconfig

MODE ?= local

# Project identity — inherited from the root Makefile's project.env include.
# Override at the command line: make arc-apply PROJECT_NAME=myproject
PROJECT_NAME    ?= panoptes
PROJECT_VERSION ?= 1.0

.PHONY: arc-init arc-plan arc-apply arc-destroy arc-output arc-pull-charts arc-setup \
        arc-check-cluster arc-load-images _arc-load-image arc-status arc-runners arc-logs arc-events arc-debug \
        arc-validate _arc-check-token _arc-check-tfvars

TF        ?= terraform
WORKSPACE ?= default

# Config files live in the mode subdirectory.
# local mode:      local/local.tfvars      + local/secrets.tfvars
# enterprise mode: enterprise/enterprise.tfvars + enterprise/secrets.tfvars
TFVARS         ?= $(MODE)/$(MODE).tfvars
SECRETS_TFVARS ?= $(MODE)/secrets.tfvars

# Pass each var-file only when the file actually exists.
TFVARS_FLAG  = $(if $(wildcard $(TFVARS)),-var-file=$(TFVARS),)
SECRETS_FLAG = $(if $(wildcard $(SECRETS_TFVARS)),-var-file=$(SECRETS_TFVARS),)

# ── Kubeconfig resolution — always read from the active tfvars ────────────────
# Handles ~ expansion (sed) and relative paths (abspath from arc/).
# local/local.tfvars sets: kubeconfig_path = "../../clusters/local/.kube/config"
# enterprise/enterprise.tfvars sets: kubeconfig_path = "~/.kube/config"
_KB_RAW      := $(shell grep -oP 'kubeconfig_path\s*=\s*"\K[^"]+' "$(CURDIR)/$(TFVARS)" 2>/dev/null | head -1)
_KB_EXP      := $(if $(_KB_RAW),$(shell echo "$(_KB_RAW)" | sed 's|^~|$(HOME)|'),$(HOME)/.kube/config)
KUBECONFIG   ?= $(if $(filter /%,$(_KB_EXP)),$(_KB_EXP),$(abspath $(CURDIR)/$(_KB_EXP)))
KUBE_CONTEXT ?= $(shell grep -oP 'kube_context\s*=\s*"\K[^"]+' "$(CURDIR)/$(TFVARS)" 2>/dev/null | head -1)

# Always pass the resolved absolute kubeconfig path to Terraform so ~ and
# relative paths are expanded consistently for both modes.
_KB_OVERRIDE  = $(if $(wildcard $(TFVARS)),-var "kubeconfig_path=$(KUBECONFIG)",)
TF_VAR_FILES  = $(TFVARS_FLAG) $(SECRETS_FLAG) $(_KB_OVERRIDE)

# Derive kind cluster name from kube_context (kind-<name> → <name>).
# _KIND_CLUSTER is empty for non-kind contexts — used to gate image pre-loading.
_KIND_CLUSTER := $(patsubst kind-%,%,$(filter kind-%,$(KUBE_CONTEXT)))
CLUSTER_NAME  ?= $(or $(_KIND_CLUSTER),$(PROJECT_NAME)-local)

# ── Shared kubectl / helm invocation shortcuts ────────────────────────────────
_KC = --kubeconfig "$(KUBECONFIG)" $(if $(KUBE_CONTEXT),--context "$(KUBE_CONTEXT)",)
_HC = --kubeconfig "$(KUBECONFIG)" $(if $(KUBE_CONTEXT),--kube-context "$(KUBE_CONTEXT)",)

ARC_NAMESPACE     ?= $(shell grep -oP 'arc_namespace\s*=\s*"\K[^"]+' "$(CURDIR)/$(TFVARS)" 2>/dev/null || echo "arc-systems")
RUNNERS_NAMESPACE ?= $(shell grep -oP 'namespace\s*=\s*"\K[^"]+' "$(CURDIR)/$(TFVARS)" 2>/dev/null | head -1 || echo "arc-runners")

# ── Chart download settings ───────────────────────────────────────────────────
# Charts are fetched via the OCI Registry HTTP API instead of `helm pull`.
# The approach:
#   1. Exchange the GitHub PAT for a short-lived ghcr.io bearer token.
#   2. Fetch the OCI manifest to obtain the chart blob digest.
#   3. Request the blob from ghcr.io with --max-redirs 0 to capture the CDN
#      redirect URL without following it.
#   4. Download the CDN URL directly using --http1.1 and a browser User-Agent.
#
# Tarballs land in $(CHARTS_DIR). Make treats them as file targets — if the
# .tgz already exists the download step is skipped entirely.
ARC_VERSION       ?= 0.9.3
CHARTS_DIR        ?= $(CURDIR)/charts

# Token resolution order:
#   1. GITHUB_TOKEN env var (already exported)
#   2. TF_VAR_github_token env var
#   3. github_token field in secrets.tfvars (no env export needed)
_SECRETS_FILE      = $(CURDIR)/$(SECRETS_TFVARS)
_SECRETS_TOKEN    := $(shell [ -f '$(_SECRETS_FILE)' ] && \
                       grep -Po '(?<=github_token\s=\s")[^"]+' '$(_SECRETS_FILE)' 2>/dev/null || true)
GITHUB_TOKEN      ?= $(or $(TF_VAR_github_token),$(_SECRETS_TOKEN))

MAX_PULL_RETRIES  ?= 5
PULL_RETRY_DELAY  ?= 4

# Controller image that kind nodes need pre-loaded (local mode only).
CONTROLLER_IMAGE  ?= ghcr.io/actions/gha-runner-scale-set-controller:$(ARC_VERSION)

CONTROLLER_CHART  := $(CHARTS_DIR)/gha-runner-scale-set-controller-$(ARC_VERSION).tgz
RUNNER_CHART      := $(CHARTS_DIR)/gha-runner-scale-set-$(ARC_VERSION).tgz

_ARC_REGISTRY     := actions/actions-runner-controller-charts
_ARC_SRC_TAG       = gha-runner-scale-set-$(ARC_VERSION)
_ARC_CHART_MT     := application/vnd.cncf.helm.chart.content.v1.tar+gzip
_ARC_SRC_URL       = https://github.com/actions/actions-runner-controller/archive/refs/tags/$(_ARC_SRC_TAG).tar.gz

help:
	@echo "ARC (Actions Runner Controller) — current MODE=$(MODE)"
	@echo ""
	@echo "  Usage:  make arc-apply [MODE=local|enterprise]"
	@echo "  Default MODE is 'local' (kind cluster)."
	@echo ""
	@echo "  Quick start (local kind cluster):"
	@echo "    cp local/local.tfvars.example local/local.tfvars     # review github_config_url"
	@echo "    cp local/secrets.tfvars.example local/secrets.tfvars # fill in credentials"
	@echo "    make arc-setup                                        # full bootstrap"
	@echo "  — or step-by-step —"
	@echo "    export TF_VAR_github_token=<PAT> && make arc-apply"
	@echo ""
	@echo "  Quick start (enterprise — any cluster):"
	@echo "    cp enterprise/enterprise.tfvars.example enterprise/enterprise.tfvars && \$$EDITOR enterprise/enterprise.tfvars"
	@echo "    cp enterprise/secrets.tfvars.example enterprise/secrets.tfvars && \$$EDITOR enterprise/secrets.tfvars"
	@echo "    make arc-apply MODE=enterprise"
	@echo ""
	@echo "  Deployment"
	@echo "  make arc-setup [MODE=local]       Full bootstrap: charts + images + apply"
	@echo "  make arc-check-cluster            Verify kind cluster is reachable (local) / kubeconfig (enterprise)"
	@echo "  make arc-load-images              Pre-load controller image into kind (local only)"
	@echo "  make arc-pull-charts              Download ARC chart tarballs (both modes)"
	@echo "  make arc-init                     terraform init"
	@echo "  make arc-plan  [MODE=...]         Download charts + terraform plan"
	@echo "  make arc-apply [MODE=...]         Download charts + terraform apply"
	@echo "  make arc-destroy [MODE=...]       terraform destroy"
	@echo "  make arc-output                   Show Terraform outputs (incl. runs-on label)"
	@echo ""
	@echo "  Observability (both modes)"
	@echo "  make arc-status   Helm release status + pod summary"
	@echo "  make arc-runners  Show runner pods"
	@echo "  make arc-logs     Tail controller logs (running pod only)"
	@echo "  make arc-events   Namespace events — use when pod is not running"
	@echo "  make arc-debug    Full snapshot: releases + pods + events"
	@echo "  make arc-validate Check GitHub auth, runner scale set status, and listener health"

_arc-check-token:
	@[ -n "$(GITHUB_TOKEN)" ] || { \
	  echo "[arc] WARNING: GitHub token not found — OCI chart pull (Method 1) will be skipped."; \
	  echo "  The source tarball fallback (Method 2, no auth) will be used instead."; \
	  echo "  To enable OCI pull, provide a token via one of:"; \
	  echo "    1. $(SECRETS_TFVARS):  github_token = \"ghp_...\""; \
	  echo "    2. env var:         export TF_VAR_github_token=<PAT>"; \
	  true; }

_arc-check-tfvars:
	@[ -f "$(TFVARS)" ] || { \
	  echo "ERROR: $(TFVARS) not found."; \
	  echo "  Copy the template and fill in the values:"; \
	  echo "    cp $(MODE)/$(MODE).tfvars.example $(TFVARS)"; \
	  exit 1; }

# ── Chart download: OCI first, source tarball fallback ───────────────────────
# Method 1 (OCI): bearer-token exchange → manifest digest → CDN redirect URL
#   → download with HTTP/1.1 + browser UA.  Retried up to MAX_PULL_RETRIES.
# Method 2 (source): public GitHub release tarball → plain tar -czf repack.
#   No auth needed; avoids ghcr.io and its CDN entirely.
arc-pull-charts: _arc-check-token
	@mkdir -p "$(CHARTS_DIR)"
	@_c="$(CONTROLLER_CHART)"; _r="$(RUNNER_CHART)"; \
	if [ -f "$$_c" ] && [ -f "$$_r" ]; then \
	  echo "[arc] Charts already cached — skipping download."; exit 0; \
	fi; \
	echo "[arc] Pulling ARC charts v$(ARC_VERSION)..."; \
	\
	_oci_ok=1; \
	for _entry in \
	    "gha-runner-scale-set-controller:$$_c" \
	    "gha-runner-scale-set:$$_r"; do \
	  _chart=$${_entry%%:*}; _out=$${_entry##*:}; \
	  if [ -f "$$_out" ]; then echo "[arc]   $$_chart: cached."; continue; fi; \
	  echo "[arc] Method 1 — OCI: $$_chart..."; \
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
	         echo "[arc]   Attempt $$_n/$(MAX_PULL_RETRIES) failed, retrying in $(PULL_RETRY_DELAY)s..."; \
	         sleep $(PULL_RETRY_DELAY); }; \
	    _n=$$(($$_n + 1)); \
	  done; \
	  [ $$_ok -eq 1 ] || { echo "[arc]   OCI exhausted for $$_chart."; _oci_ok=0; }; \
	done; \
	\
	if [ $$_oci_ok -eq 0 ] || ! [ -f "$$_c" ] || ! [ -f "$$_r" ]; then \
	  echo "[arc] Method 2 — source tarball (no auth required)..."; \
	  _tmpdir=$$(mktemp -d); \
	  _tag="$(_ARC_SRC_TAG)"; \
	  _src="$(_ARC_SRC_URL)"; \
	  echo "[arc]   Fetching $$_src ..."; \
	  curl -fSL --retry 3 "$$_src" -o "$$_tmpdir/src.tar.gz" \
	  && tar -xzf "$$_tmpdir/src.tar.gz" -C "$$_tmpdir" \
	  && _charts="$$_tmpdir/actions-runner-controller-$$_tag/charts" \
	  && { [ -f "$$_c" ] || tar -czf "$$_c" -C "$$_charts" gha-runner-scale-set-controller; } \
	  && { [ -f "$$_r" ] || tar -czf "$$_r" -C "$$_charts" gha-runner-scale-set; } \
	  && rm -rf "$$_tmpdir" \
	  || { rm -rf "$$_tmpdir"; echo "[arc] ERROR: source tarball fallback failed."; exit 1; }; \
	fi; \
	\
	[ -f "$$_c" ] && [ -f "$$_r" ] || { \
	  echo "[arc] ERROR: chart acquisition failed via all methods."; \
	  echo "  Release page (for manual download):"; \
	  echo "    https://github.com/actions/actions-runner-controller/releases/tag/$(_ARC_SRC_TAG)"; \
	  exit 1; }
	@echo "[arc] All charts ready."

# ── Core Terraform targets ────────────────────────────────────────────────────
arc-init:
	$(TF) init -input=false

arc-plan: arc-init arc-pull-charts _arc-check-tfvars
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) plan $(TF_VAR_FILES)

arc-apply: arc-init arc-pull-charts _arc-check-tfvars arc-check-cluster arc-load-images
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) apply -auto-approve $(TF_VAR_FILES)

# destroy does not need charts — Terraform only calls helm uninstall.
arc-destroy: arc-init _arc-check-tfvars
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) destroy -auto-approve $(TF_VAR_FILES)

arc-output:
	$(TF) output

# ── Cluster check — kind and any kubeconfig target ────────────────────────────
# For kind clusters (kube_context = "kind-<name>"), also verifies the cluster
# is running via `kind get clusters`. For all other clusters, only the
# kubeconfig file and kubectl connectivity are checked.
arc-check-cluster:
	@echo "[arc] Checking cluster ($(or $(KUBE_CONTEXT),current context))..."
	@[ -f "$(KUBECONFIG)" ] || { \
	  echo "ERROR: kubeconfig not found at $(KUBECONFIG)."; \
	  echo "  Update kubeconfig_path in $(TFVARS)."; \
	  exit 1; }
	@if [ -n "$(_KIND_CLUSTER)" ]; then \
	  kind get clusters 2>/dev/null | grep -Fxq "$(_KIND_CLUSTER)" || { \
	    echo "ERROR: kind cluster '$(_KIND_CLUSTER)' is not running."; \
	    echo "  Start it first:  make apply  (from the repo root)"; \
	    exit 1; }; \
	fi
	@kubectl $(_KC) get nodes -o name >/dev/null 2>&1 || { \
	  echo "ERROR: cannot reach cluster. Check kubeconfig_path and kube_context in $(TFVARS)."; \
	  exit 1; }
	@echo "[arc] Cluster is ready."

# ── Image pre-loading ─────────────────────────────────────────────────────────
# Runs only when targeting a kind cluster (kube_context starts with "kind-").
# Automatically skipped for non-kind clusters — images are pulled by
# in-cluster containerd in that case.
#
# Uses docker save | ctr import directly to avoid kind's --all-platforms flag.
# For ghcr.io images, authenticates using credentials from secrets.tfvars via
# scripts/ghcr-login.sh before pulling.
_arc-load-image:
	@_img="$(IMAGE)"; \
	if docker image inspect "$$_img" >/dev/null 2>&1; then \
	  echo "[arc]   $$_img found locally — loading into kind via 'kind load docker-image'..."; \
	  kind load docker-image "$$_img" --name "$(CLUSTER_NAME)" \
	  && echo "[arc]   ✓ $$_img loaded into kind." \
	  || echo "[arc]   WARNING: failed to inject $$_img into kind."; \
	else \
	  echo "[arc]   Pulling $$_img..."; \
	  if echo "$$_img" | grep -q '^ghcr\.io/'; then \
	    echo "[arc]   Image is on ghcr.io — authenticating via GitHub App..."; \
	    bash "$(CURDIR)/scripts/ghcr-login.sh" "$(CURDIR)/$(SECRETS_TFVARS)" || \
	      { echo "[arc]   WARNING: ghcr.io login failed — pull may fail without auth."; }; \
	  fi; \
	  if docker pull --platform linux/amd64 "$$_img"; then \
	    echo "[arc]   Loading $$_img into kind..."; \
	    docker save "$$_img" | \
	      docker exec --privileged -i "$(CLUSTER_NAME)-control-plane" \
	        ctr --namespace=k8s.io images import --snapshotter=overlayfs -; \
	    echo "[arc]   ✓ $$_img loaded into kind."; \
	  elif GITHUB_TOKEN="$(GITHUB_TOKEN)" KIND_CLUSTER="$(CLUSTER_NAME)" \
	      bash "$(CURDIR)/scripts/load-oci-image.sh" "$$_img" 2>/dev/null; then \
	    echo "[arc]   ✓ $$_img loaded via OCI download."; \
	  else \
	    echo "[arc]   WARNING: could not pre-load $$_img — in-cluster pull will be attempted."; \
	  fi; \
	fi

arc-load-images:
	@if [ -z "$(_KIND_CLUSTER)" ]; then \
	  echo "[arc] Not a kind cluster — skipping image pre-load (in-cluster containerd will pull)."; \
	  exit 0; \
	fi
	@echo "[arc] Pre-loading images into kind cluster '$(CLUSTER_NAME)'..."
	@$(MAKE) -f "$(CURDIR)/arc.mk" _arc-load-image IMAGE="$(CONTROLLER_IMAGE)" \
	  CLUSTER_NAME="$(CLUSTER_NAME)" GITHUB_TOKEN="$(GITHUB_TOKEN)"
	@echo "[arc] Loading runner images from $(TFVARS)..."
	@_runner_images=$$(grep -oP 'runner_image\s*=\s*(optional\([^,]+,\s*)?"?\K[^")\s]+' \
	  "$(CURDIR)/$(TFVARS)" 2>/dev/null | sort -u); \
	[ -n "$$_runner_images" ] || { \
	  echo "[arc]   No runner_image entries found in $(TFVARS) — using default ghcr.io/actions/runner:latest"; \
	  _runner_images="ghcr.io/actions/runner:latest"; }; \
	for _img in $$_runner_images; do \
	  $(MAKE) -f "$(CURDIR)/arc.mk" _arc-load-image IMAGE="$$_img" \
	    CLUSTER_NAME="$(CLUSTER_NAME)" GITHUB_TOKEN="$(GITHUB_TOKEN)"; \
	done
	@echo "[arc] All images are ready in '$(CLUSTER_NAME)'."

arc-setup:
	@if [ -n "$(_KIND_CLUSTER)" ]; then \
	  bash "$(CURDIR)/scripts/arc-local-setup.sh"; \
	else \
	  echo "[arc] Non-kind cluster detected — running arc-apply directly (MODE=$(MODE))."; \
	  $(MAKE) -f "$(CURDIR)/arc.mk" arc-apply MODE=$(MODE); \
	fi

# ── Observability ─────────────────────────────────────────────────────────────
arc-status:
	@echo "[arc] Helm releases:"
	@helm $(_HC) list -n $(ARC_NAMESPACE) 2>/dev/null || true
	@helm $(_HC) list -A --selector 'name!=arc' 2>/dev/null \
	  | grep -v '^NAME' | grep -v '^arc ' || true
	@echo ""
	@echo "[arc] Controller pods:"
	@kubectl $(_KC) get pods -n $(ARC_NAMESPACE) 2>/dev/null || echo "  (namespace not found)"

arc-runners:
	@kubectl $(_KC) get pods -n $(RUNNERS_NAMESPACE) 2>/dev/null \
	  || echo "[arc] No runner pods found (namespace may not exist yet)."

# arc-logs: streams controller logs when the pod is Running.
# If the pod is in ImagePullBackOff / ErrImagePull the container never started
# and kubectl logs has nothing to show. The target detects this and redirects
# to arc-events, which reads kubelet Warning events instead.
arc-logs:
	@_pod=$$(kubectl $(_KC) \
	  get pods -n $(ARC_NAMESPACE) \
	  -l app.kubernetes.io/name=gha-rs-controller \
	  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null); \
	[ -n "$$_pod" ] || { \
	  echo "[arc] No controller pod found in $(ARC_NAMESPACE)."; \
	  echo "  Run 'make arc-status' or 'make arc-events' for details."; \
	  exit 1; }; \
	_waiting=$$(kubectl $(_KC) \
	  get pod "$$_pod" -n $(ARC_NAMESPACE) \
	  -o jsonpath='{.status.containerStatuses[0].state.waiting.reason}' 2>/dev/null); \
	if [ "$$_waiting" = "ImagePullBackOff" ] || [ "$$_waiting" = "ErrImagePull" ]; then \
	  echo "[arc] Pod $$_pod is in $$_waiting — container never started, no logs available."; \
	  echo "  Use 'make arc-events' to see kubelet pull errors."; \
	  echo "  Fix:  make arc-load-images  (pre-loads controller image into kind)"; \
	  exit 1; \
	fi; \
	kubectl $(_KC) -n $(ARC_NAMESPACE) logs "$$_pod" -f

# arc-events: kubelet events for the ARC controller namespace.
arc-events:
	@echo "[arc] Events in $(ARC_NAMESPACE) (newest last):"
	@kubectl $(_KC) get events -n $(ARC_NAMESPACE) --sort-by='.lastTimestamp' 2>/dev/null \
	  || echo "  (no events or namespace not found)"

# arc-debug: full cluster snapshot — releases, pods, and events in one view.
arc-debug:
	@echo "════ Helm releases ════════════════════════════════════════"
	@helm $(_HC) list -A 2>/dev/null || true
	@echo ""
	@echo "════ Controller pods ($(ARC_NAMESPACE)) ═══════════════════"
	@kubectl $(_KC) get pods -n $(ARC_NAMESPACE) -o wide 2>/dev/null \
	  || echo "  (namespace not found)"
	@echo ""
	@echo "════ Runner pods ($(RUNNERS_NAMESPACE)) ════════════════════"
	@kubectl $(_KC) get pods -n $(RUNNERS_NAMESPACE) -o wide 2>/dev/null \
	  || echo "  (no runner pods yet)"
	@echo ""
	@echo "════ Events — $(ARC_NAMESPACE) (newest last, last 15) ══════"
	@kubectl $(_KC) get events -n $(ARC_NAMESPACE) \
	  --sort-by='.lastTimestamp' 2>/dev/null | tail -15 \
	  || echo "  (no events)"

arc-validate:
	@echo "[arc] ── Validating ARC configuration (MODE=$(MODE)) ─────────────────────"
	@echo ""
	@echo "[arc] 1. Secrets file"
	@[ -f "$(CURDIR)/$(SECRETS_TFVARS)" ] \
	  && echo "      ✓ $(SECRETS_TFVARS) exists" \
	  || { echo "      ✗ $(SECRETS_TFVARS) not found — copy from $(MODE)/secrets.tfvars.example"; exit 1; }
	@_auth_type=$$(grep -oP 'auth_type\s*=\s*"\K[^"]+' "$(CURDIR)/$(TFVARS)" 2>/dev/null | head -1 || echo "pat"); \
	if [ "$$_auth_type" = "app" ]; then \
	  _app_id=$$(grep -oP 'github_app_id\s*=\s*"\K[^"]+' "$(CURDIR)/$(SECRETS_TFVARS)" 2>/dev/null | head -1); \
	  _inst_id=$$(grep -oP 'github_app_installation_id\s*=\s*"\K[^"]+' "$(CURDIR)/$(SECRETS_TFVARS)" 2>/dev/null); \
	  _pem=$$(awk '/BEGIN RSA PRIVATE KEY/,/END RSA PRIVATE KEY/' "$(CURDIR)/$(SECRETS_TFVARS)" 2>/dev/null); \
	  [ -n "$$_app_id" ]  || { echo "      ✗ github_app_id missing in $(SECRETS_TFVARS)"; exit 1; }; \
	  [ -n "$$_inst_id" ] || { echo "      ✗ github_app_installation_id missing in $(SECRETS_TFVARS)"; exit 1; }; \
	  [ -n "$$_pem" ]     || { echo "      ✗ github_app_private_key PEM not found in $(SECRETS_TFVARS)"; exit 1; }; \
	  echo "      App ID: $$_app_id  |  Installation ID: $$_inst_id"; \
	  echo "      ✓ All GitHub App credential fields present"; \
	else \
	  _token=$$(grep -oP 'github_token\s*=\s*"\K[^"]+' "$(CURDIR)/$(SECRETS_TFVARS)" 2>/dev/null | head -1); \
	  [ -n "$$_token" ] || { echo "      ✗ github_token missing in $(SECRETS_TFVARS)"; exit 1; }; \
	  echo "      ✓ GitHub PAT present"; \
	fi
	@echo ""
	@echo "[arc] 2. Controller logs — recent GitHub auth result"
	@_last_ok=$$(kubectl $(_KC) \
	  logs -n $(ARC_NAMESPACE) deploy/$$(kubectl $(_KC) \
	    get deploy -n $(ARC_NAMESPACE) -o jsonpath='{.items[0].metadata.name}' 2>/dev/null) \
	  2>/dev/null | grep 'getting access token' | tail -1); \
	_last_err=$$(kubectl $(_KC) \
	  logs -n $(ARC_NAMESPACE) deploy/$$(kubectl $(_KC) \
	    get deploy -n $(ARC_NAMESPACE) -o jsonpath='{.items[0].metadata.name}' 2>/dev/null) \
	  2>/dev/null | grep '"level":"error"' | tail -1); \
	if [ -n "$$_last_err" ]; then \
	  _code=$$(echo "$$_last_err" | grep -oP 'StatusCode \K[0-9]+' || echo "unknown"); \
	  _msg=$$(echo "$$_last_err"  | grep -oP '"error":\s*"\K[^"]+' || echo "see controller logs"); \
	  echo "      ✗ Last error ($$_code): $$_msg"; \
	  [ "$$_code" = "404" ] && echo "      Hint: GitHub App lacks Administration:Write permission on the repo/org"; \
	  [ "$$_code" = "401" ] && echo "      Hint: App ID, installation ID, or private key is incorrect"; \
	else \
	  echo "      ✓ No errors in controller logs"; \
	  [ -n "$$_last_ok" ] && echo "      Last auth: $$_last_ok" || true; \
	fi
	@echo ""
	@echo "[arc] 3. Listener pod"
	@_listener=$$(kubectl $(_KC) \
	  get pods -n $(ARC_NAMESPACE) -l app.kubernetes.io/component=runner-scale-set-listener \
	  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null); \
	if [ -z "$$_listener" ]; then \
	  echo "      ✗ No listener pod found — ARC may not have registered with GitHub yet"; \
	  echo "      Run: make arc-debug MODE=$(MODE)"; \
	else \
	  _phase=$$(kubectl $(_KC) \
	    get pod "$$_listener" -n $(ARC_NAMESPACE) -o jsonpath='{.status.phase}' 2>/dev/null); \
	  echo "      Pod: $$_listener  →  $$_phase"; \
	  if [ "$$_phase" = "Running" ]; then \
	    echo "      ✓ Listener is running and connected to GitHub"; \
	    _stats=$$(kubectl $(_KC) \
	      logs -n $(ARC_NAMESPACE) "$$_listener" 2>/dev/null \
	      | grep 'statistics' | tail -1 | grep -oP '"statistics":\s*"\K[^"]+'); \
	    [ -n "$$_stats" ] && echo "      Stats: $$_stats" || true; \
	  else \
	    echo "      ✗ Listener not running (run: make arc-events MODE=$(MODE))"; \
	  fi; \
	fi
	@echo ""
	@echo "[arc] 4. Runner scale sets"
	@kubectl $(_KC) \
	  get AutoscalingRunnerSet -A \
	  -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,MIN:.spec.minRunners,MAX:.spec.maxRunners' \
	  2>/dev/null || echo "      (none found)"
	@echo ""
	@echo "[arc] ── Validation complete ─────────────────────────────────────────────"
