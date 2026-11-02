#!/usr/bin/env bash
# setup.sh — Install prerequisites and boot Tessera local services.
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
#   docker     Check credential helpers and ensure the Docker daemon is reachable
#   services   Build runner image and start SonarQube + ZAP
#
# Usage:
#   bash automation/scripts/setup.sh
#
# Debian/Ubuntu (apt) only.

set -Eeuo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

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
  $SUDO apt-get install -y "$@"
}

_apt_has_candidate() {
  local candidate
  candidate=$(apt-cache policy "$1") || return
  LC_ALL=C grep -Eq '^[[:space:]]*Candidate: [^[:space:]]+' <<< "$candidate" &&
    ! grep -Eq '^[[:space:]]*Candidate: \(none\)' <<< "$candidate"
}

_prepare_docker_config() {
  local config_dir="${DOCKER_CONFIG:-$HOME/.docker}"
  local config_file="$config_dir/config.json"
  [ -f "$config_file" ] || return 0

  if ! jq -e '
    type == "object" and
    ((.credsStore // "") | type == "string") and
    ((.credHelpers // {}) | type == "object" and all(.[]; type == "string"))
  ' "$config_file" >/dev/null; then
    _red "   Invalid Docker credential configuration: $config_file"
    return 1
  fi

  local helper entry
  local missing=()
  while IFS= read -r helper; do
    if ! command -v "docker-credential-$helper" >/dev/null 2>&1; then
      missing+=("$helper")
      _yellow "   Missing docker-credential-$helper; ignoring it for this setup run."
    fi
  done < <(jq -r '
    [(.credsStore // empty), ((.credHelpers // {})[])]
    | unique[] | select(length > 0)
  ' "$config_file")
  [ "${#missing[@]}" -gt 0 ] || return 0

  config_dir="$(cd "$config_dir" && pwd)"
  _DOCKER_CONFIG_TEMP="$(mktemp -d)"
  trap 'rm -rf -- "$_DOCKER_CONFIG_TEMP"' EXIT
  # Keep contexts, CLI plugins and Buildx state available under the temporary config.
  for entry in "$config_dir"/* "$config_dir"/.[!.]* "$config_dir"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    [ "${entry##*/}" = config.json ] && continue
    ln -s -- "$entry" "$_DOCKER_CONFIG_TEMP/${entry##*/}"
  done
  jq --argjson missing "$(printf '%s\n' "${missing[@]}" | jq -R . | jq -s .)" '
    if (.credsStore as $store | $missing | index($store)) != null
    then del(.credsStore) else . end
    | if .credHelpers != null then
        .credHelpers |= with_entries(
          select(.value as $helper | $missing | index($helper) | not)
        )
      else . end
  ' "$config_file" > "$_DOCKER_CONFIG_TEMP/config.json"
  chmod 600 "$_DOCKER_CONFIG_TEMP/config.json"
  export DOCKER_CONFIG="$_DOCKER_CONFIG_TEMP"
  _yellow "   Original Docker config unchanged. Credentials in missing helpers are unavailable."
  _yellow "   Private images may require restoring the helper and re-running setup."
}

# ── 0. Dependency snapshot ───────────────────────────────────────────────────
_step "Dependency status"
_print_dep_table || true   # informational only — installs below will fix gaps

# ── 1. Base apt dependencies ──────────────────────────────────────────────────
_step "Installing base apt dependencies"
if command -v curl >/dev/null 2>&1 && command -v git  >/dev/null 2>&1 && \
   command -v jq   >/dev/null 2>&1 && command -v make >/dev/null 2>&1 && \
   command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  _skip
else
  $SUDO apt-get update -y -qq
  _pkgs=(ca-certificates curl git jq make lsb-release gnupg)
  if ! command -v docker >/dev/null 2>&1; then
    _pkgs+=(docker.io)
  fi
  if ! docker compose version >/dev/null 2>&1; then
    _compose_package=""
    for _candidate in docker-compose-v2 docker-compose-plugin; do
      if LC_ALL=C _apt_has_candidate "$_candidate"; then
        _compose_package="$_candidate"
        break
      fi
    done
    if [ -z "$_compose_package" ]; then
      _red "   No Docker Compose v2 package is available in the configured APT repositories."
      _red "   Enable a repository providing docker-compose-v2 or follow https://docs.docker.com/engine/install/."
      exit 1
    fi
    _pkgs+=("$_compose_package")
  fi
  _apt_install "${_pkgs[@]}"
  if ! docker compose version; then
    _red "   Docker Compose v2 is not usable after installation. Review the APT output above."
    exit 1
  fi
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
_step "Checking Docker credential helpers"
_prepare_docker_config

_step "Ensuring Docker daemon is running"
if command -v systemctl >/dev/null 2>&1; then
  $SUDO systemctl enable --now docker >/dev/null 2>&1 || true
fi
if ! docker info >/dev/null 2>&1; then
  _red "   Docker daemon is not reachable by the current user. Start Docker and check 'docker info'."
  if [ -n "$SUDO" ] && $SUDO docker info >/dev/null 2>&1; then
    _yellow "   Docker requires sudo. Configure Docker access, then log in again and re-run setup:"
    _yellow "     sudo usermod -aG docker \"\$USER\""
    _yellow "   Docker group membership grants root-level privileges."
  fi
  exit 1
fi
_green "   Docker daemon is up"

# ── 9. Build images and start services ───────────────────────────────────────
_step "Building runner image and starting services"
echo "   Building runner image..."
docker compose --profile build build runner
echo "   Starting SonarQube and ZAP..."
docker compose up -d sonarqube zap 2>&1 | sed 's/^/   /'
echo "   Service status:"
docker compose ps sonarqube zap 2>/dev/null | sed 's/^/   /'
_ok

# ── Final validation ─────────────────────────────────────────────────────────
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
echo "  Validate your environment:"
echo "    make help"
echo "    make list"
echo "    make dotnet"
echo
echo "  When done, free all resources with:"
echo "    make clean-all"
_bold "════════════════════════════════════════════════"
