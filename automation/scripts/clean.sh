#!/usr/bin/env bash
# clean.sh — Stop all Panoptes local services and reclaim disk / memory.
#
# What this script cleans (all sections run by default):
#
#   compose    docker compose down --remove-orphans
#              Stops sonarqube, argocd, zap and removes their containers.
#   runner     ${PROJECT_NAME}-runner self-hosted container stop + remove.
#   arc        ARC Helm releases (arc-systems / arc-runners) via terraform destroy.
#              Skipped automatically if the kind cluster is not reachable.
#   volumes    Compose named volumes: sonarqube_data, sonarqube_extensions,
#              sonarqube_logs, zap_reports.
#   artifacts  .outputs/ directory (Act build + upload artifacts).
#   charts     Pre-pulled ARC chart tarballs (infrastructure/arc/*/charts/).
#   cache      Docker builder cache + Go module/build cache.
#   cluster    Local cluster infrastructure via terraform destroy
#              (test-app, ArgoCD, kind cluster ${PROJECT_NAME}-local).
#              Skipped automatically if no Terraform state is found.
#
# Usage:
#   bash automation/scripts/clean.sh               # prompts for confirmation
#   bash automation/scripts/clean.sh --force       # no prompt
#   bash automation/scripts/clean.sh --no-volumes  # keep Docker volumes
#   bash automation/scripts/clean.sh --no-arc      # skip ARC Helm teardown
#   bash automation/scripts/clean.sh --no-cluster  # keep kind cluster running
#   bash automation/scripts/clean.sh --no-cache    # skip builder / Go prune
#
# Must be run from the repository root.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

# ── Project configuration ────────────────────────────────────────────────────
if [ -f "$REPO_ROOT/project.env" ]; then
  set -a; source "$REPO_ROOT/project.env"; set +a
fi
PROJECT_NAME="${PROJECT_NAME:-panoptes}"

# ── Flags ─────────────────────────────────────────────────────────
FORCE=0
DO_VOLUMES=1
DO_ARC=1
DO_CLUSTER=1
DO_CACHE=1

for arg in "$@"; do
  case "$arg" in
    --force|-f)     FORCE=1 ;;
    --no-volumes)   DO_VOLUMES=0 ;;
    --no-arc)       DO_ARC=0 ;;
    --no-cluster)   DO_CLUSTER=0 ;;
    --no-cache)     DO_CACHE=0 ;;
    --help|-h)
      sed -n '/^[^#]/q; /^# /{ s/^# \?//; p }' "$0"
      exit 0
      ;;
  esac
done

# ── Colours ───────────────────────────────────────────────────────────────────
_green()  { printf '\033[32m%s\033[0m\n' "$*"; }
_yellow() { printf '\033[33m%s\033[0m\n' "$*"; }
_dim()    { printf '\033[2m%s\033[0m\n'  "$*"; }
_bold()   { printf '\033[1m%s\033[0m\n'  "$*"; }
_step()   { echo; printf '\033[1m── %s\033[0m\n' "$*"; }
_skip()   { _dim "   skipped"; }
_ok()     { _green "   done"; }

# ── Summary + confirmation ────────────────────────────────────────────────────
echo
_bold "Panoptes clean — resources that will be removed:"
echo "  • Docker Compose services (sonarqube, argocd, zap) — containers removed"
[ "$DO_VOLUMES" -eq 1 ]  && echo "  • Docker named volumes (sonarqube_data, sonarqube_extensions, sonarqube_logs, zap_reports)"
echo "  • ${PROJECT_NAME}-runner self-hosted container"
[ "$DO_ARC" -eq 1 ]      && echo "  • ARC Helm releases (arc-systems / arc-runners) — skipped if cluster is down"
[ "$DO_CLUSTER" -eq 1 ]  && echo "  • Local cluster infrastructure (test-app, ArgoCD, kind cluster ${PROJECT_NAME}-local)"
echo "  • .outputs/ artifact directory"
echo "  • ARC chart tarballs (infrastructure/arc/charts/)"
[ "$DO_CACHE" -eq 1 ]    && echo "  • Docker builder cache"
[ "$DO_CACHE" -eq 1 ]    && command -v go >/dev/null 2>&1 && echo "  • Go module + build cache"
echo

if [ "$FORCE" -eq 0 ]; then
  read -r -p "Continue? [y/N] " _ans
  [[ "$_ans" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 0; }
fi

ERRORS=0

# ── Compose services ──────────────────────────────────────────────────────────
_step "Stopping Compose services"
if [ -f "docker-compose.yml" ]; then
  if [ "$DO_VOLUMES" -eq 1 ]; then
    docker compose -f docker-compose.yml down --remove-orphans -v 2>&1 \
      | grep -v "^$" | sed 's/^/   /' || { _yellow "   compose down failed (continuing)"; ERRORS=$((ERRORS+1)); }
  else
    docker compose -f docker-compose.yml down --remove-orphans 2>&1 \
      | grep -v "^$" | sed 's/^/   /' || { _yellow "   compose down failed (continuing)"; ERRORS=$((ERRORS+1)); }
  fi
  _ok
else
  _skip
fi

# ── Self-hosted runner container ──────────────────────────────────────────────
_step "Removing self-hosted runner container"
if docker ps -a --format '{{.Names}}' | grep -Fxq "${PROJECT_NAME}-runner"; then
  docker stop "${PROJECT_NAME}-runner" 2>/dev/null || true
  docker rm   "${PROJECT_NAME}-runner" 2>/dev/null || true
  _ok
else
  _dim "   ${PROJECT_NAME}-runner not running"
fi

# ── ARC Helm releases ─────────────────────────────────────────────────────────
_step "Tearing down ARC Helm releases"
if [ "$DO_ARC" -eq 0 ]; then
  _skip
else
  _ARC_KUBECONFIG="$REPO_ROOT/infrastructure/clusters/local/.kube/config"
  _ARC_KUBE_CTX="kind-${PROJECT_NAME}-local"

  if [ -f "$_ARC_KUBECONFIG" ] && \
     kubectl --kubeconfig "$_ARC_KUBECONFIG" --context "$_ARC_KUBE_CTX" \
       get nodes -o name >/dev/null 2>&1; then
    make arc-destroy 2>&1 \
      | grep -v "^$" | sed 's/^/   /' || { _yellow "   arc destroy failed (continuing)"; ERRORS=$((ERRORS+1)); }
    _ok
  else
    _dim "   kind cluster not reachable — skipping Helm teardown"
  fi
fi

# ── Local cluster infrastructure ──────────────────────────────────────────────
# Runs terraform destroy in infrastructure/clusters/local — removes test-app,
# ArgoCD, all in-cluster Helm releases, and the kind cluster itself.
_step "Destroying local cluster infrastructure"
if [ "$DO_CLUSTER" -eq 0 ]; then
  _skip
else
  _INFRA_DIR="infrastructure/clusters/local"
  _INFRA_KUBECONFIG="$_INFRA_DIR/.kube/config"
  _INFRA_TFVARS="$_INFRA_DIR/.tfvars"

  if [ ! -f "$_INFRA_TFVARS" ]; then
    _dim "   $_INFRA_TFVARS not found — skipping cluster destroy"
  elif kind get clusters 2>/dev/null | grep -Fxq "${PROJECT_NAME}-local" || \
       [ -f "$_INFRA_DIR/terraform.tfstate" ]; then
    (cd "$_INFRA_DIR" && \
      terraform init -input=false -reconfigure 2>&1 | tail -1 | sed 's/^/   /' && \
      terraform destroy -auto-approve -var-file=.tfvars \
        -var "general_runner_image=${PROJECT_NAME}/general-runner:${PROJECT_VERSION:-1.0}" 2>&1 \
        | grep -E '(Destroying|Destroyed|Error|Warning|complete)' | sed 's/^/   /') \
      || { _yellow "   cluster destroy failed (continuing)"; ERRORS=$((ERRORS+1)); }
    # Belt-and-suspenders: delete kind cluster directly if it still exists.
    kind delete cluster --name "${PROJECT_NAME}-local" 2>/dev/null || true
    _ok
  else
    _dim "   no cluster or Terraform state found — skipping"
  fi
fi

# ── Act artifact outputs ───────────────────────────────────────────────────────
_step "Removing Act artifact outputs (.outputs/)"
if [ -d ".outputs" ]; then
  _size=$(du -sh .outputs 2>/dev/null | cut -f1)
  rm -rf .outputs
  _green "   removed .outputs/ (${_size:-?})"
else
  _dim "   .outputs/ not found"
fi

# ── ARC chart tarballs ────────────────────────────────────────────────────────
_step "Removing ARC chart tarballs"
_removed=0
for _charts_dir in infrastructure/arc/charts; do
  if [ -d "$_charts_dir" ]; then
    _size=$(du -sh "$_charts_dir" 2>/dev/null | cut -f1)
    rm -rf "$_charts_dir"
    _green "   removed $_charts_dir (${_size:-?})"
    _removed=$((_removed+1))
  fi
done
[ "$_removed" -eq 0 ] && _dim "   no chart tarballs found"

# ── Docker build cache ────────────────────────────────────────────────────────
_step "Pruning Docker builder cache"
if [ "$DO_CACHE" -eq 0 ]; then
  _skip
else
  _before=$(docker system df --format '{{.BuildCache}}' 2>/dev/null | awk '{print $3}' || echo "?")
  docker builder prune -f 2>&1 | tail -2 | sed 's/^/   /' || true
  _ok
fi

# ── Go build cache ────────────────────────────────────────────────────────────
_step "Cleaning Go build cache"
if [ "$DO_CACHE" -eq 0 ]; then
  _skip
elif ! command -v go >/dev/null 2>&1; then
  _dim "   go not found — skipping"
else
  go clean -cache -modcache 2>/dev/null && _ok || _dim "   go clean failed (non-fatal)"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo
if [ "$ERRORS" -eq 0 ]; then
  _bold "Clean complete."
else
  _yellow "Clean complete with $ERRORS non-fatal error(s) — review output above."
fi
echo
echo "  To rebuild images:       make build"
echo "  To restart SonarQube:    make sonar-start"
echo "  To redeploy ARC:         make arc-local-setup"
echo "  To recreate cluster:     make apply"
