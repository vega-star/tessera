#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# migrate-repo.sh
#
# Merges a source repository's history into a Terraform-provisioned GitHub
# target repository, preserving all managed scaffolding (.github/**, helm/**).
#
# The target repo was created via create-repo.yml and carries its own initial
# git history (auto_init commit + Terraform-pushed files).  Running this
# script after creation brings in the actual source code while keeping the
# CI/CD scaffolding that Terraform owns intact.
#
# Conflict resolution strategy:
#   MANAGED_PATHS prefixes (.github/, helm/)  → keep target  ("ours")
#   Everything else                           → keep source  ("theirs")
#
# Required environment variables:
#   TARGET_REPO_URL   Authenticated HTTPS URL of the target GitHub repository
#                     (must already exist — created via create-repo.yml)
#   SOURCE_REPO_URL   Authenticated HTTPS URL or local path of the source repo
#
# Optional environment variables:
#   SOURCE_BRANCH     Branch to migrate from source           (default: main)
#   TARGET_BRANCH     Branch in target to receive the merge   (default: main)
#   MANAGED_PATHS     Space-separated path prefixes to keep from target on
#                     conflict                                (default: ".github helm")
#   GIT_USER_NAME     Git commit author name                  (default: "GitHub Actions")
#   GIT_USER_EMAIL    Git commit author e-mail                (default: "actions@github.com")
#   MIGRATION_LABEL   Short label embedded in the merge commit message
#
# Standalone example:
#   export TARGET_REPO_URL="https://x-access-token:<token>@github.com/Org/new-repo.git"
#   export SOURCE_REPO_URL="https://x-access-token:<token>@github.com/OldOrg/old-repo.git"
#   export SOURCE_BRANCH=develop
#   bash migrate-repo.sh
#
# For Azure DevOps sources, use migrate-repo-ado.sh instead.
# ---------------------------------------------------------------------------

set -euo pipefail

[[ "${1:-}" == "--help" || "${1:-}" == "-h" ]] && {
  sed -n '/^# Required/,/^# -----------/{ /^# ---/d; s/^# \{0,3\}//; p; }' "$0" >&2
  exit 0
}

IS_GH_ACTIONS="${GITHUB_ACTIONS:-false}"

log_group() {
  if [[ "$IS_GH_ACTIONS" == "true" ]]; then
    echo "::group::$*"
  else
    printf '\n  %s\n' "$*"
  fi
}
end_group() { [[ "$IS_GH_ACTIONS" == "true" ]] && echo "::endgroup::"; }
log_error() {
  if [[ "$IS_GH_ACTIONS" == "true" ]]; then
    echo "::error::$*"
  else
    echo "ERROR: $*" >&2
  fi
}

# Parameters
if [[ -z "${TARGET_REPO_URL:-}" || -z "${SOURCE_REPO_URL:-}" ]]; then
  log_error "TARGET_REPO_URL and SOURCE_REPO_URL are required. Run with --help for usage."
  exit 1
fi

SOURCE_BRANCH="${SOURCE_BRANCH:-main}"
TARGET_BRANCH="${TARGET_BRANCH:-main}"
MANAGED_PATHS="${MANAGED_PATHS:-.github helm}"
GIT_USER_NAME="${GIT_USER_NAME:-GitHub Actions}"
GIT_USER_EMAIL="${GIT_USER_EMAIL:-actions@github.com}"

COMMIT_MSG="migrate: merge source repository history [skip ci]"
if [[ -n "${MIGRATION_LABEL:-}" ]]; then
  COMMIT_MSG="migrate: merge ${MIGRATION_LABEL} into ${TARGET_BRANCH} [skip ci]"
fi

git config --global user.name  "$GIT_USER_NAME"
git config --global user.email "$GIT_USER_EMAIL"

WORK_DIR=$(mktemp -d)
trap 'rm -rf "$WORK_DIR"' EXIT

log_group "Clone target repository"
git clone "$TARGET_REPO_URL" "$WORK_DIR/target"
cd "$WORK_DIR/target"
git checkout "$TARGET_BRANCH"
echo "  target tip: $(git rev-parse --short HEAD) on ${TARGET_BRANCH}"
end_group

log_group "Fetch source repository"
git remote add source "$SOURCE_REPO_URL"
git fetch source "$SOURCE_BRANCH"
echo "  source tip: $(git rev-parse --short "source/${SOURCE_BRANCH}") on ${SOURCE_BRANCH}"
end_group

log_group "Merge source into target (allow-unrelated-histories)"
MERGE_EXIT=0
git merge "source/${SOURCE_BRANCH}" \
  --allow-unrelated-histories \
  --no-ff \
  --no-commit || MERGE_EXIT=$?

if [[ $MERGE_EXIT -ne 0 ]]; then
  # A non-zero exit with an absent MERGE_HEAD means git could not even begin
  # the merge (bad ref, network error, etc.).  With MERGE_HEAD present git
  # reached the merge phase but found conflicts — that is expected here.
  if [[ ! -f ".git/MERGE_HEAD" ]]; then
    log_error "git merge failed before reaching a mergeable state."
    log_error "Verify TARGET_REPO_URL, SOURCE_REPO_URL, and branch names."
    exit "$MERGE_EXIT"
  fi
  echo "  Conflicts detected — resolution strategy will be applied."
fi
end_group

log_group "Resolve conflicts"
CONFLICTS=$(git diff --name-only --diff-filter=U 2>/dev/null || true)

if [[ -n "$CONFLICTS" ]]; then
  while IFS= read -r file; do
    managed=false
    for prefix in $MANAGED_PATHS; do
      case "$file" in
        "${prefix}" | "${prefix}/"*)
          managed=true
          break
          ;;
      esac
    done

    if $managed; then
      printf "  [keep target / ours]   %s\n" "$file"
      git checkout --ours   -- "$file"
    else
      printf "  [keep source / theirs] %s\n" "$file"
      git checkout --theirs -- "$file"
    fi
  done <<< "$CONFLICTS"
else
  echo "  No conflicts to resolve."
fi
end_group

log_group "Commit merge"
git add -A
git commit -m "$COMMIT_MSG"
end_group

log_group "Push to origin/${TARGET_BRANCH}"
git push origin "$TARGET_BRANCH"
end_group

echo ""
echo "Migration complete."
echo "Recent history:"
git --no-pager log --oneline -5
