.PHONY: arc-init arc-plan arc-apply arc-destroy arc-output arc-pull-charts _arc-check-token _arc-check-tfvars

TF                ?= terraform
TFVARS            ?= .tfvars
SECRETS_TFVARS    ?= secrets.tfvars
WORKSPACE         ?= default

# Pass each var-file only when the file actually exists.
TFVARS_FLAG        = $(if $(wildcard $(TFVARS)),-var-file=$(TFVARS),)
SECRETS_FLAG       = $(if $(wildcard $(SECRETS_TFVARS)),-var-file=$(SECRETS_TFVARS),)
TF_VAR_FILES       = $(TFVARS_FLAG) $(SECRETS_FLAG)

# ── Chart download settings ───────────────────────────────────────────────────
# Same curl-based OCI API approach as arc/local — bypasses CDN connection-reset
# issues by downloading the blob directly with --http1.1 + browser User-Agent.
# Supply the PAT via TF_VAR_ghcr_token (read:packages scope is sufficient).
ARC_VERSION       ?= 0.9.3
CHARTS_DIR        ?= $(CURDIR)/charts

# GHCR_TOKEN resolution order:
#   1. TF_VAR_ghcr_token env var
#   2. github_token field in secrets.tfvars (same PAT works for read:packages)
_SECRETS_FILE      = $(CURDIR)/$(SECRETS_TFVARS)
_SECRETS_TOKEN    := $(shell [ -f '$(_SECRETS_FILE)' ] && \
                       grep -Po '(?<=github_token\s=\s")[^"]+' '$(_SECRETS_FILE)' 2>/dev/null || true)
GHCR_TOKEN        ?= $(or $(TF_VAR_ghcr_token),$(_SECRETS_TOKEN))

MAX_PULL_RETRIES  ?= 5
PULL_RETRY_DELAY  ?= 4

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
	@echo "Enterprise ARC (Actions Runner Controller) targets"
	@echo ""
	@echo "  Prerequisites:"	@echo "    cp .tfvars.example .tfvars && \$$EDITOR .tfvars  (set github_config_url at minimum)"	@echo "    kubectl configured for the target cluster"
	@echo "    export TF_VAR_ghcr_token=<PAT with read:packages>  (chart download)"
	@echo "    export TF_VAR_github_token=<PAT>  (if auth_type = pat)"
	@echo "    or set TF_VAR_github_app_* vars   (if auth_type = app)"
	@echo "  See INSTRUCTIONS.md for full setup details."
	@echo ""
	@echo "  make arc-pull-charts  Download ARC chart tarballs (auto dependency of apply/plan)"
	@echo "  make arc-init         terraform init"
	@echo "  make arc-plan         Download charts + terraform plan"
	@echo "  make arc-apply        Download charts + terraform apply"
	@echo "  make arc-destroy      terraform destroy"
	@echo "  make arc-output       Show Terraform outputs (incl. runs-on label)"

_arc-check-token:
	@[ -n "$(GHCR_TOKEN)" ] || { \
	  echo "ERROR: TF_VAR_ghcr_token is not set."; \
	  echo "  Export it first:  export TF_VAR_ghcr_token=<PAT with read:packages>"; \
	  exit 1; }

_arc-check-tfvars:
	@[ -f "$(TFVARS)" ] || { \
	  echo "ERROR: $(TFVARS) not found."; \
	  echo "  Copy the template and fill in the values:"; \
	  echo "    cp .tfvars.example .tfvars"; \
	  echo "  At minimum set:  github_config_url"; \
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
	      -u "token:$(GHCR_TOKEN)" \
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

arc-init:
	$(TF) init -input=false

arc-plan: arc-init arc-pull-charts
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) plan $(TF_VAR_FILES)

arc-apply: arc-init arc-pull-charts
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) apply -auto-approve $(TF_VAR_FILES)

# destroy does not need charts — Terraform only calls helm uninstall.
arc-destroy: arc-init
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)
	$(TF) destroy -auto-approve $(TF_VAR_FILES)

arc-output:
	$(TF) output
