#!/usr/bin/env bash
# load-oci-image.sh
# Downloads an OCI image from ghcr.io using the CDN browser-UA workaround,
# assembles a Docker-save-format archive, and loads it into a kind cluster.
# This is only needed due to a firewall block on ghcr.io's CDN for non-browser agents.
# After the CDN is accessible, this should be removed promptly.
#
# Required env vars:
#   GITHUB_TOKEN  — PAT with read:packages scope
#   KIND_CLUSTER  — kind cluster name (e.g. panoptes-local)
#
# Arguments:
#   $1  full image reference with tag  (e.g. ghcr.io/actions/gha-runner-scale-set-controller:0.9.3)
#
# Dependencies: curl, jq, tar, kind
set -euo pipefail

FULL_REF="${1?Usage: $0 <image>:<tag>}"
GITHUB_TOKEN="${GITHUB_TOKEN:-}"
KIND_CLUSTER="${KIND_CLUSTER?KIND_CLUSTER env var is required}"

# ── Parse image ref ───────────────────────────────────────────────────────────
REGISTRY="${FULL_REF%%/*}"            # ghcr.io
REST="${FULL_REF#*/}"                 # actions/gha-runner-scale-set-controller:0.9.3
REPO="${REST%%:*}"                    # actions/gha-runner-scale-set-controller
TAG="${REST##*:}"                     # 0.9.3

UA="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

log() { echo "[load-image] $*"; }

# ── Curl config file (keeps credentials out of process listing) ───────────────
# Credentials passed via -u or -H on the command line are visible in
# /proc/PID/cmdline and ps(1). A curl config file is owner-readable only
# and never appears in the argument list.
TMPDIR=$(mktemp -d)
CURL_CFG=$(mktemp --tmpdir="${TMPDIR}" curl-auth.XXXXXXXXXX)
chmod 600 "${CURL_CFG}"
trap 'rm -rf "${TMPDIR}"' EXIT

# ── Get bearer token ──────────────────────────────────────────────────────────
log "Fetching bearer token for ${REGISTRY}/${REPO}..."
if [ -n "${GITHUB_TOKEN}" ]; then
  # Authenticated — needed for private packages; also works for public.
  # Write PAT into the curl config file instead of passing on the command line.
  printf 'user = "token:%s"\n' "${GITHUB_TOKEN}" > "${CURL_CFG}"
  TOK=$(curl -fsSL --http1.1 --config "${CURL_CFG}" \
    "https://${REGISTRY}/token?scope=repository:${REPO}:pull&service=${REGISTRY}" \
    | jq -r .token)
else
  # Anonymous — works for public ghcr.io packages.
  log "  (no GITHUB_TOKEN set — using anonymous token)"
  TOK=$(curl -fsSL --http1.1 \
    "https://${REGISTRY}/token?scope=repository:${REPO}:pull&service=${REGISTRY}" \
    | jq -r .token)
fi

# Replace config content with the short-lived bearer token for all subsequent
# registry calls. The PAT is no longer needed after this point.
printf 'header = "Authorization: Bearer %s"\n' "${TOK}" > "${CURL_CFG}"

# ── Blob download helper (CDN workaround) ─────────────────────────────────────
# ghcr.io redirects blob requests to pkg-containers.githubusercontent.com CDN.
# The CDN resets HTTP/2 connections from non-browser agents. Fix:
#   1. Capture the CDN redirect URL without following it (--max-redirs 0).
#   2. Download the CDN URL directly with --http1.1 + browser UA.
download_blob() {
  local digest="$1" outfile="$2"
  local blob_url="https://${REGISTRY}/v2/${REPO}/blobs/${digest}"
  local cdn
  cdn=$(curl -sSo /dev/null --http1.1 --max-redirs 0 \
    --config "${CURL_CFG}" \
    -w '%{redirect_url}' "${blob_url}")
  if [ -n "${cdn}" ]; then
    log "  → CDN (${digest:7:16}...): using browser UA redirect"
    # CDN URLs are pre-signed and do not require auth headers.
    curl -fSL --http1.1 --retry 3 -A "${UA}" -o "${outfile}" "${cdn}"
  else
    log "  → direct (${digest:7:16}...): no CDN redirect"
    curl -fSL --http1.1 --config "${CURL_CFG}" -o "${outfile}" "${blob_url}"
  fi
}

# ── Fetch manifest ────────────────────────────────────────────────────────────
log "Fetching manifest for ${FULL_REF}..."
ACCEPT_HDR="Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json"
RAW=$(curl -fsSL --http1.1 \
  --config "${CURL_CFG}" \
  -H "${ACCEPT_HDR}" \
  "https://${REGISTRY}/v2/${REPO}/manifests/${TAG}")

MEDIA=$(echo "${RAW}" | jq -r '.mediaType // ""')

if echo "${MEDIA}" | grep -qE "index|manifest\.list"; then
  log "Manifest list detected — selecting linux/amd64 manifest..."
  MANIFEST_DIGEST=$(echo "${RAW}" | \
    jq -r '.manifests[] | select(.platform.os=="linux" and .platform.architecture=="amd64") | .digest' \
    | head -1)
  MANIFEST=$(curl -fsSL --http1.1 \
    --config "${CURL_CFG}" \
    -H "Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json" \
    "https://${REGISTRY}/v2/${REPO}/manifests/${MANIFEST_DIGEST}")
else
  log "Single manifest — using directly."
  MANIFEST="${RAW}"
fi

# ── Download blobs into temp dir ──────────────────────────────────────────────

log "Downloading config blob..."
CONFIG_DIGEST=$(echo "${MANIFEST}" | jq -r '.config.digest')
CONFIG_SHA=$(echo "${CONFIG_DIGEST}" | sed 's/sha256://')
download_blob "${CONFIG_DIGEST}" "${TMPDIR}/${CONFIG_SHA}.json"

log "Downloading layer blobs..."
LAYER_LIST="[]"
while IFS= read -r LAYER_DIGEST; do
  LSHA=$(echo "${LAYER_DIGEST}" | sed 's/sha256://')
  mkdir -p "${TMPDIR}/${LSHA}"
  download_blob "${LAYER_DIGEST}" "${TMPDIR}/${LSHA}/layer.tar"
  LAYER_LIST=$(echo "${LAYER_LIST}" | jq --arg l "${LSHA}/layer.tar" '. + [$l]')
done < <(echo "${MANIFEST}" | jq -r '.layers[].digest')

# ── Assemble Docker-save-format archive ───────────────────────────────────────
log "Assembling Docker image archive..."
printf '[{"Config":"%s.json","RepoTags":["%s"],"Layers":%s}]\n' \
  "${CONFIG_SHA}" "${FULL_REF}" "${LAYER_LIST}" \
  > "${TMPDIR}/manifest.json"

IMAGE_TAR="${TMPDIR}/image.tar"
tar -cf "${IMAGE_TAR}" -C "${TMPDIR}" --exclude='image.tar' .

# ── Load into kind ────────────────────────────────────────────────────────────
log "Loading into kind cluster '${KIND_CLUSTER}'..."
kind load image-archive "${IMAGE_TAR}" --name "${KIND_CLUSTER}"
log "Done: ${FULL_REF} is available in '${KIND_CLUSTER}'."
