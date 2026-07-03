#!/usr/bin/env bash
# setup.sh — Install prerequisites and boot Panoptes local services.
#
# What this script does:
#
#   deps       Install base apt packages (curl, git, jq, make, docker, etc.)
#   kind       Install kind (Kubernetes-in-Docker) if missing
#   kubectl    Install kubectl if missing
#   terraform  Install Terraform >=1.7 if missing
#   helm       Install Helm 3 if missing
#   go         Install Go >=1.21 if missing (needed for controller image build)
#   act        Install nektos/act if missing
#   docker     Ensure the Docker daemon is reachable
#   services   Build runner image and start SonarQube + ZAP
#
# Usage:
#   bash automation/scripts/setup.sh
#
# Debian/Ubuntu (apt) only.

set -Eeuo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

# ── Project configuration ────────────────────────────────────────────────────
if [ -f "$REPO_ROOT/project.env" ]; then
  set -a
  # shellcheck disable=SC1090,SC1091
  source "$REPO_ROOT/project.env"
  set +a
fi
PROJECT_NAME="${PROJECT_NAME:-panoptes}"
PROJECT_VERSION="${PROJECT_VERSION:-1.0}"
GITHUB_ORG="${GITHUB_ORG:-vega-star}"

# ── Colours (matching clean.sh) ───────────────────────────────────────────────
_green()  { printf '\033[32m%s\033[0m\n' "$*"; }
_yellow() { printf '\033[33m%s\033[0m\n' "$*"; }
_red()    { printf '\033[31m%s\033[0m\n' "$*"; }
_dim()    { printf '\033[2m%s\033[0m\n'  "$*"; }
_bold()   { printf '\033[1m%s\033[0m\n'  "$*"; }
_step()   { echo; printf '\033[1m%s\033[0m\n' "$*"; }
_ok()     { _green "   done"; }
_skip()   { _dim "   already installed — skipping"; }

SUDO=""
[ "${EUID}" -ne 0 ] && SUDO="sudo"

# ── Dependency check helpers (read automation/env/pkglist) ───────────────────
PKGLIST="$REPO_ROOT/automation/env/pkglist"

_tool_version() {
  case "$1" in
    docker)    docker version --format '{{.Client.Version}}' 2>/dev/null | head -1 ;;
    compose)   docker compose version 2>/dev/null | grep -oP '[0-9]+\.[0-9]+\.[0-9]+' | head -1 ;;
    curl)      curl --version 2>/dev/null | head -1 | awk '{print $2}' ;;
    git)       git --version 2>/dev/null | awk '{print $3}' ;;
    jq)        jq --version 2>/dev/null | tr -d 'jq-' ;;
    make)      make --version 2>/dev/null | head -1 | awk '{print $3}' ;;
    kind)      kind version 2>/dev/null | grep -oP '(?<=v)[0-9.]+' | head -1 ;;
    kubectl)   kubectl version --client 2>/dev/null | grep -oP '(?<=v)[0-9.]+' | head -1 ;;
    terraform) terraform version 2>/dev/null | head -1 | grep -oP '[0-9]+\.[0-9]+\.[0-9]+' ;;
    helm)      helm version --short 2>/dev/null | grep -oP '[0-9]+\.[0-9]+\.[0-9]+' | head -1 ;;
    act)       act --version 2>/dev/null | grep -oP '[0-9]+\.[0-9]+\.[0-9]+' | head -1 ;;
    go)        go version 2>/dev/null | grep -oP '(?<=go)[0-9.]+' | head -1 ;;
    *)         echo "" ;;
  esac
}

# Returns 0 if installed_ver ($1) >= min_ver ($2).
_ver_gte() { [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$2" ]; }

# Prints a status table for every entry in pkglist.
# Returns the number of required tools that are missing or outdated.
_print_dep_table() {
  [ ! -f "$PKGLIST" ] && { _yellow "   pkglist not found: $PKGLIST"; return 0; }
  local _missing=0
  printf '  %-11s %-11s %-11s %s\n' "TOOL" "REQUIRED" "INSTALLED" "STATUS"
  printf '  %-11s %-11s %-11s %s\n' "-----------" "-----------" "-----------" "-------"
  while IFS='|' read -r _n _min _req _desc || [ -n "$_n" ]; do
    [[ "$_n" =~ ^[[:space:]]*# ]] && continue
    [[ -z "${_n//[[:space:]]/}" ]]  && continue
    _n="${_n//[[:space:]]/}"
    _min="${_min//[[:space:]]/}"
    _req="${_req//[[:space:]]/}"
    local _cur; _cur=$(_tool_version "$_n")
    if [ -z "$_cur" ]; then
      local _mark
      [ "$_req" = "y" ] \
        && _mark=$(printf '\033[31m✗ missing\033[0m') \
        || _mark=$(printf '\033[33m- missing (opt)\033[0m')
      printf '  %-11s %-11s %-11s %s\n' "$_n" ">=$_min" "missing" "$_mark"
      [ "$_req" = "y" ] && _missing=$((_missing + 1))
    elif _ver_gte "$_cur" "$_min"; then
      printf '  %-11s %-11s %-11s %s\n' "$_n" ">=$_min" "$_cur" "$(printf '\033[32m✓ ok\033[0m')"
    else
      local _mark
      [ "$_req" = "y" ] \
        && _mark=$(printf '\033[33m⚠ outdated\033[0m') \
        || _mark=$(printf '\033[33m⚠ outdated (opt)\033[0m')
      printf '  %-11s %-11s %-11s %s\n' "$_n" ">=$_min" "$_cur" "$_mark"
      [ "$_req" = "y" ] && _missing=$((_missing + 1))
    fi
  done < "$PKGLIST"
  return $_missing
}

_apt_install() {
  $SUDO apt-get install -y "$@" >/dev/null 2>&1
}

# ── 0. Dependency snapshot ───────────────────────────────────────────────────
_step "Dependency status"
_print_dep_table || true   # informational only — installs below will fix gaps

# ── 1. Base apt dependencies ──────────────────────────────────────────────────
_step "Installing base apt dependencies"
# Check for docker (either engine or desktop)
_docker_installed=false
if docker version >/dev/null 2>&1; then
  _docker_installed=true
fi

if command -v curl >/dev/null 2>&1 && command -v git  >/dev/null 2>&1 && \
   command -v jq   >/dev/null 2>&1 && command -v make >/dev/null 2>&1 && \
   command -v docker >/dev/null 2>&1 && command -v docker-compose >/dev/null 2>&1; then
  _skip
else
  $SUDO apt-get update -y -qq
  # Build package list, excluding docker packages if already installed
  _pkgs="ca-certificates curl git jq make lsb-release gnupg"
  $_docker_installed || _pkgs="$_pkgs docker.io docker-compose-plugin"
  _apt_install $_pkgs
  _ok
fi

# ── 2. kind ───────────────────────────────────────────────────────────────────
_step "Checking kind"
_KIND_VERSION="v0.26.0"
if command -v kind >/dev/null 2>&1; then
  _dim "   $(kind version)"
  _skip
else
  echo "   Installing kind $_KIND_VERSION..."
  curl -fsSLo /tmp/kind \
    "https://kind.sigs.k8s.io/dl/${_KIND_VERSION}/kind-linux-amd64"
  chmod +x /tmp/kind
  $SUDO mv /tmp/kind /usr/local/bin/kind
  _ok
fi

# ── 3. kubectl ────────────────────────────────────────────────────────────────
_step "Checking kubectl"
if command -v kubectl >/dev/null 2>&1; then
  _dim "   $(kubectl version --client --short 2>/dev/null || kubectl version --client 2>/dev/null | head -1)"
  _skip
else
  echo "   Installing kubectl (latest stable)..."
  _kubectl_ver=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
  curl -fsSLo /tmp/kubectl \
    "https://dl.k8s.io/release/${_kubectl_ver}/bin/linux/amd64/kubectl"
  chmod +x /tmp/kubectl
  $SUDO mv /tmp/kubectl /usr/local/bin/kubectl
  _ok
fi

# ── 4. Terraform ──────────────────────────────────────────────────────────────
_step "Checking Terraform (>=1.7 required)"
if command -v terraform >/dev/null 2>&1; then
  _dim "   $(terraform version | head -1)"
  _skip
else
  echo "   Installing Terraform via HashiCorp apt repo..."
  curl -fsSL https://apt.releases.hashicorp.com/gpg \
    | $SUDO gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
  echo "deb [arch=amd64 signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] \
https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
    | $SUDO tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
  $SUDO apt-get update -y -qq
  _apt_install terraform
  _ok
fi

# ── 5. Helm ───────────────────────────────────────────────────────────────────
_step "Checking Helm 3"
if command -v helm >/dev/null 2>&1; then
  _dim "   $(helm version --short)"
  _skip
else
  echo "   Installing Helm 3..."
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 \
    | bash >/dev/null
  _ok
fi

# ── 6. Go ─────────────────────────────────────────────────────────────────────
_step "Checking Go (>=1.21 required for controller image build)"
# Check well-known install paths before relying on PATH alone.
_go_bin=""
for _candidate in go /usr/lib/go-1.24/bin/go /usr/local/go/bin/go; do
  if command -v "$_candidate" >/dev/null 2>&1; then
    _go_bin="$_candidate"; break
  fi
done

if [ -n "$_go_bin" ]; then
  _dim "   $($_go_bin version)"
  _skip
else
  echo "   Installing Go 1.24 via apt..."
  $SUDO apt-get update -y -qq
  _apt_install golang-1.24
  export PATH="/usr/lib/go-1.24/bin:$PATH"
  _yellow "   Add to your shell profile:  export PATH=\"/usr/lib/go-1.24/bin:\$PATH\""
  _ok
fi

# ── 7. act ────────────────────────────────────────────────────────────────────
_step "Checking act (nektos/act)"
if command -v act >/dev/null 2>&1; then
  _dim "   $(act --version 2>/dev/null | head -1)"
  _skip
else
  echo "   Installing act..."
  curl -fsSL https://raw.githubusercontent.com/nektos/act/master/install.sh \
    | $SUDO bash -s -- -b /usr/local/bin >/dev/null
  command -v act >/dev/null 2>&1 || {
    _red "   act installation failed. Install manually: https://github.com/nektos/act"
    exit 1
  }
  _ok
fi

# ── 8. Docker daemon ──────────────────────────────────────────────────────────
_step "Ensuring Docker daemon is running"
if command -v systemctl >/dev/null 2>&1; then
  $SUDO systemctl enable --now docker >/dev/null 2>&1 || true
fi
if ! docker info >/dev/null 2>&1 && ! $SUDO docker info >/dev/null 2>&1; then
  _red "   Docker daemon is not reachable. Start Docker and re-run."
  exit 1
fi
_green "   Docker daemon is up"
if ! docker info >/dev/null 2>&1 && $SUDO docker info >/dev/null 2>&1; then
  _yellow "   Note: docker requires sudo. Run the following and re-login to fix:"
  _yellow "     sudo usermod -aG docker \"\$USER\""
fi

# ── 9. Build images and start services ───────────────────────────────────────
_step "Building runner image and starting services"
echo "   Building runner image..."
docker compose --profile build build runner
echo "   Starting SonarQube and ZAP..."
docker compose up -d sonarqube zap 2>&1 | sed 's/^/   /'
echo "   Service status:"
docker compose ps sonarqube zap 2>/dev/null | sed 's/^/   /'
_ok

# ── 10. Provision local kind cluster ──────────────────────────────────────
_step "Provisioning local kind cluster"
_CLUSTER_NAME="${PROJECT_NAME}-local"
if kind get clusters 2>/dev/null | grep -qx "$_CLUSTER_NAME"; then
  _dim "   Kind cluster '${_CLUSTER_NAME}' already running"
else
  echo "   Creating kind cluster '${_CLUSTER_NAME}'..."
  make apply
  _ok
fi

# ── 11. Build and load ARC runner image ──────────────────────────────────
_step "Building and loading ARC runner image"
_ARC_IMG="${PROJECT_NAME}/arc-runner:${PROJECT_VERSION}"
if docker image inspect "$_ARC_IMG" >/dev/null 2>&1; then
  _dim "   ${_ARC_IMG} already built"
else
  echo "   Building ${_ARC_IMG}..."
  make arc-runner-build
  _ok
fi
if kind get clusters 2>/dev/null | grep -qx "$_CLUSTER_NAME"; then
  echo "   Loading runner images into kind cluster..."
  make arc-load-images
else
  _yellow "   Cluster not up yet — run 'make arc-load-images' after 'make apply' succeeds"
fi

# ── 12. ARC credentials ────────────────────────────────────────────────
_step "Checking ARC credentials"
_SECRETS="$REPO_ROOT/infrastructure/arc/local/secrets.tfvars"
_EXAMPLE="${_SECRETS}.example"
if [ -f "$_SECRETS" ]; then
  _dim "   secrets.tfvars already exists"
else
  if [ -f "$_EXAMPLE" ]; then
    cp "$_EXAMPLE" "$_SECRETS"
    _yellow "   Created infrastructure/runners/arc/local/secrets.tfvars from example."
  fi
  _yellow "   Fill in GitHub App credentials in secrets.tfvars, then run:"
  _yellow "     make arc-setup"
fi

# ── 13. Update .actrc runner image reference ──────────────────────────────
_step "Updating .actrc"
_ACTRC="$REPO_ROOT/.act/.actrc"
if [ -f "$_ACTRC" ]; then
  sed -i "s|^-P ubuntu-latest=.*|-P ubuntu-latest=${PROJECT_NAME}/general-runner:${PROJECT_VERSION}|" "$_ACTRC"
  _dim "   -P ubuntu-latest=${PROJECT_NAME}/general-runner:${PROJECT_VERSION}"
  _ok
fi

# ── Final validation ──────────────────────────────────────────────────────────
_step "Validating installed dependencies"
if ! _print_dep_table; then
  _red "   One or more required tools are still missing. Re-run setup or install manually."
  exit 1
fi
_ok

# ── Done ──────────────────────────────────────────────────────────────────────
echo
_bold "════════════════════════════════════════════════"
_green "  Setup complete."
echo
echo "  Project: ${PROJECT_NAME}  (edit project.env to rename)"
echo
echo "  Act workflow targets:"
echo "    make list       # list available jobs"
echo "    make dotnet     # run .NET workflow"
echo
echo "  ARC (Actions Runner Controller):"
echo "    make arc-setup  # deploy ARC — fill secrets.tfvars first"
echo "    make arc-status # check controller and runner pods"
echo
echo "  When done, free all resources with:"
echo "    make clean-all"
_bold "════════════════════════════════════════════════"
