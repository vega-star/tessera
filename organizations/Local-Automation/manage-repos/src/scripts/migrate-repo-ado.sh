#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# migrate-repo-ado.sh
#
# Azure DevOps entry point for migrate-repo.sh.
#
# Constructs an authenticated HTTPS clone URL from ADO-specific variables and
# delegates all git operations to migrate-repo.sh (which lives alongside this
# script).  Usable both locally and from the 'Migrate Repository' Actions
# workflow.
#
# Required environment variables:
#   ADO_ORG           Azure DevOps organisation name  (e.g. contoso)
#   ADO_PROJECT       Azure DevOps project name       (e.g. "Backend Services")
#   ADO_REPO          Repository name inside the project
#   ADO_PAT           Personal Access Token with 'Code (Read)' scope
#   TARGET_REPO_URL   Authenticated HTTPS URL of the target GitHub repository
#                     (must already exist — created via create-repo.yml)
#
# Optional environment variables (forwarded to migrate-repo.sh):
#   SOURCE_BRANCH     Branch to migrate from source           (default: main)
#   TARGET_BRANCH     Branch in target to receive the merge   (default: main)
#   MANAGED_PATHS     Space-separated path prefixes to keep from target on
#                     conflict                                (default: ".github helm")
#   GIT_USER_NAME     Git commit author name                  (default: "GitHub Actions")
#   GIT_USER_EMAIL    Git commit author e-mail                (default: "actions@github.com")
#   MIGRATION_LABEL   Overrides the auto-generated commit label
#
# Standalone example:
#   export TARGET_REPO_URL="https://x-access-token:<token>@github.com/Org/new-repo.git"
#   export ADO_ORG="contoso"
#   export ADO_PROJECT="Backend Services"
#   export ADO_REPO="billing-api"
#   export ADO_PAT="<personal-access-token>"
#   export SOURCE_BRANCH=develop
#   bash migrate-repo-ado.sh
# ---------------------------------------------------------------------------

set -euo pipefail

[[ "${1:-}" == "--help" || "${1:-}" == "-h" ]] && {
  sed -n '/^# Required/,/^# -----------/{ /^# ---/d; s/^# \{0,3\}//; p; }' "$0" >&2
  exit 0
}


IS_GH_ACTIONS="${GITHUB_ACTIONS:-false}"

log_error() {
  if [[ "$IS_GH_ACTIONS" == "true" ]]; then
    echo "::error::$*"
  else
    echo "ERROR: $*" >&2
  fi
}


missing=()
[[ -z "${ADO_ORG:-}"    ]] && missing+=("ADO_ORG")
[[ -z "${ADO_PROJECT:-}" ]] && missing+=("ADO_PROJECT")
[[ -z "${ADO_REPO:-}"   ]] && missing+=("ADO_REPO")
[[ -z "${ADO_PAT:-}"    ]] && missing+=("ADO_PAT")
[[ -z "${TARGET_REPO_URL:-}" ]] && missing+=("TARGET_REPO_URL")

if [[ ${#missing[@]} -gt 0 ]]; then
  log_error "Missing required environment variables: ${missing[*]}"
  log_error "Run with --help for usage."
  exit 1
fi

urlencode_path() {
  printf '%s' "$1" \
    | sed 's/ /%20/g; s/#/%23/g; s/?/%3F/g; s/&/%26/g; s/+/%2B/g'
}

urlencode_credential() {
  printf '%s' "$1" \
    | sed 's/+/%2B/g; s|/|%2F|g; s/=/%3D/g'
}

ADO_ORG_ENC=$(urlencode_path     "$ADO_ORG")
ADO_PROJECT_ENC=$(urlencode_path "$ADO_PROJECT")
ADO_REPO_ENC=$(urlencode_path    "$ADO_REPO")
ADO_PAT_ENC=$(urlencode_credential "$ADO_PAT")

export SOURCE_REPO_URL="https://pat:${ADO_PAT_ENC}@dev.azure.com/${ADO_ORG_ENC}/${ADO_PROJECT_ENC}/_git/${ADO_REPO_ENC}"
export MIGRATION_LABEL="${MIGRATION_LABEL:-${ADO_ORG}/${ADO_PROJECT}/${ADO_REPO}}"


SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec bash "${SCRIPT_DIR}/migrate-repo.sh"
