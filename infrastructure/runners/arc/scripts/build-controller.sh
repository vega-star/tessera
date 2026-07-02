#!/usr/bin/env bash
# build-controller.sh
# Builds the ARC gha-runner-scale-set-controller image from the GitHub source
# tarball (no CDN required) and loads it into a kind cluster.
#
# Used as the Method 3 fallback when ghcr.io / pkg-containers.githubusercontent.com
# is unreachable (TLS fingerprint or CDN block).
#
# Arguments:
#   $1  ARC version (e.g. 0.9.3)
#   $2  kind cluster name (e.g. panoptes-local)
#   $3  image tag to produce (e.g. ghcr.io/actions/gha-runner-scale-set-controller:0.9.3)
#
# Dependencies: go >= 1.21, docker, kind, curl, tar
set -euo pipefail

ARC_VERSION="${1?Usage: $0 <version> <kind-cluster> <image-tag>}"
KIND_CLUSTER="${2?}"
IMAGE_TAG="${3?}"

SRC_TAG="gha-runner-scale-set-${ARC_VERSION}"
SRC_URL="https://github.com/actions/actions-runner-controller/archive/refs/tags/${SRC_TAG}.tar.gz"
TMPDIR=$(mktemp -d)
trap 'rm -rf "${TMPDIR}"' EXIT

log() { echo "[build-controller] $*"; }

# ── Verify dependencies ───────────────────────────────────────────────────────
for cmd in go docker kind curl tar; do
  command -v "${cmd}" >/dev/null 2>&1 || { log "ERROR: ${cmd} is required but not found."; exit 1; }
done

GO_VER=$(go version | awk '{print $3}' | sed 's/go//')
log "Using Go ${GO_VER}"

# ── Download source tarball ───────────────────────────────────────────────────
log "Downloading ARC ${ARC_VERSION} source from ${SRC_URL}..."
curl -fSL --retry 3 "${SRC_URL}" -o "${TMPDIR}/src.tar.gz"
tar -xzf "${TMPDIR}/src.tar.gz" -C "${TMPDIR}"
SRC_DIR="${TMPDIR}/actions-runner-controller-${SRC_TAG}"

# ── Compile binaries ──────────────────────────────────────────────────────────
log "Downloading Go modules..."
(cd "${SRC_DIR}" && go mod download 2>&1 | grep -v '^go: downloading' || true)

log "Compiling controller binaries (CGO_ENABLED=0 linux/amd64)..."
OUT="${TMPDIR}/out"
mkdir -p "${OUT}"
(
  cd "${SRC_DIR}"
  LDFLAGS="-s -w \
    -X 'github.com/actions/actions-runner-controller/build.Version=${ARC_VERSION}' \
    -X 'github.com/actions/actions-runner-controller/build.CommitSHA=source'"
  export CGO_ENABLED=0 GOOS=linux GOARCH=amd64
  go build -trimpath -ldflags="${LDFLAGS}" -o "${OUT}/manager" main.go
  go build -trimpath -ldflags="-s -w" -o "${OUT}/ghalistener" ./cmd/ghalistener
  go build -trimpath -ldflags="-s -w" -o "${OUT}/github-runnerscaleset-listener" ./cmd/githubrunnerscalesetlistener
  go build -trimpath -ldflags="-s -w" -o "${OUT}/github-webhook-server" ./cmd/githubwebhookserver
  go build -trimpath -ldflags="-s -w" -o "${OUT}/actions-metrics-server" ./cmd/actionsmetricsserver
  go build -trimpath -ldflags="-s -w" -o "${OUT}/sleep" ./cmd/sleep
)
log "Binaries compiled."

# ── Build Docker image ────────────────────────────────────────────────────────
log "Building Docker image ${IMAGE_TAG}..."
cat > "${OUT}/Dockerfile" <<'DOCKERFILE'
FROM gcr.io/distroless/static:nonroot
WORKDIR /
COPY manager .
COPY ghalistener .
COPY github-runnerscaleset-listener .
COPY github-webhook-server .
COPY actions-metrics-server .
COPY sleep .
USER 65532:65532
ENTRYPOINT ["/manager"]
DOCKERFILE

docker build -t "${IMAGE_TAG}" "${OUT}/"

# ── Load into kind ────────────────────────────────────────────────────────────
log "Loading ${IMAGE_TAG} into kind cluster '${KIND_CLUSTER}'..."
kind load docker-image "${IMAGE_TAG}" --name "${KIND_CLUSTER}"
log "Done: ${IMAGE_TAG} is available in '${KIND_CLUSTER}'."
