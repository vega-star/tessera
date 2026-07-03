#!/usr/bin/env bash
# Entrypoint for the self-hosted self-hosted GitHub Actions runner container.
#
# Behaviour:
#   1. On first start (no .runner credential file): validates the supplied URL,
#      then registers the runner with GitHub.
#   2. Starts run.sh, which keeps the listener alive and handles self-updates.
#   3. On SIGTERM / SIGINT (container stop): gracefully deregisters the runner
#      from GitHub before exiting so it does not show as "Offline" in the UI.
#
# Required environment variables:
#   GITHUB_URL    — URL of the target repository OR organisation.
#                   The shape of this URL determines the runner scope and the
#                   token source — they MUST match:
#
#                   Shape                              Scope   Token source
#                   ──────────────────────────────────────────────────────────
#                   https://github.com/ORG            org     Org  Settings → Actions → Runners
#                   https://github.com/OWNER/REPO     repo    Repo Settings → Actions → Runners
#
#   RUNNER_TOKEN  — time-limited registration token from GitHub.
#                   Expires after 1 hour; a new one is needed for each fresh
#                   registration.
#
# Optional environment variables:
#   RUNNER_NAME   — display name of the runner  (default: self-hosted-runner)
#   RUNNER_LABELS — comma-separated label list   (default: self-hosted,linux)

set -euo pipefail

RUNNER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${RUNNER_DIR}"

# ── Graceful deregistration ─────────────────────────────────────────────────
_cleanup() {
    echo "[runner] Received stop signal — deregistering from GitHub..."
    if [[ -f .runner && -n "${RUNNER_TOKEN:-}" ]]; then
        ./config.sh remove --token "${RUNNER_TOKEN}" --unattended 2>/dev/null || true
    fi
    echo "[runner] Deregistered. Goodbye."
    exit 0
}
trap _cleanup SIGTERM SIGINT

# ── Registration (first start only) ─────────────────────────────────────────
if [[ ! -f .runner ]]; then
    : "${GITHUB_URL:?[runner] ERROR: GITHUB_URL must be set (see header comment for correct format)}"
    : "${RUNNER_TOKEN:?[runner] ERROR: RUNNER_TOKEN must be set}"

    # ── Validate URL shape and print token-source guidance ──────────────────
    # Strip trailing slash, then count the number of non-empty path segments.
    _url="${GITHUB_URL%/}"
    # Remove scheme + host (https://github.com) to get the path
    _path="${_url#https://github.com}"
    _path="${_path#/}"   # strip leading slash

    # Count segments by removing everything that is not a slash
    _segments=$(echo "${_path}" | tr -cd '/' | wc -c)
    # _segments == 0 → org URL  (ORG)
    # _segments == 1 → repo URL (OWNER/REPO)
    # anything else is malformed

    if [[ -z "${_path}" ]]; then
        echo "[runner] ERROR: GITHUB_URL='${GITHUB_URL}' looks like the bare GitHub root."
        echo "         Set it to one of:"
        echo "           https://github.com/YOUR_ORG             (org-level runner)"
        echo "           https://github.com/YOUR_ORG/YOUR_REPO   (repo-level runner)"
        exit 1
    fi

    if (( _segments == 0 )); then
        _scope="organisation"
        _token_hint="Org Settings → Actions → Runners → New runner"
    elif (( _segments == 1 )); then
        _scope="repository"
        _token_hint="Repo Settings → Actions → Runners → New self-hosted runner"
    else
        echo "[runner] ERROR: GITHUB_URL='${GITHUB_URL}' has too many path segments."
        echo "         Expected:"
        echo "           https://github.com/ORG             (org-level)"
        echo "           https://github.com/OWNER/REPO      (repo-level)"
        exit 1
    fi

    echo "[runner] URL scope  : ${_scope} (${_url})"
    echo "[runner] Token must come from: ${_token_hint}"
    echo "[runner] Registering '${RUNNER_NAME:-self-hosted-runner}'..."

    ./config.sh \
        --url    "${_url}" \
        --token  "${RUNNER_TOKEN}" \
        --name   "${RUNNER_NAME:-self-hosted-runner}" \
        --labels "${RUNNER_LABELS:-self-hosted,linux}" \
        --unattended \
        --replace
    echo "[runner] Registration complete."
else
    echo "[runner] Existing registration found — skipping config."
fi

# ── Start the listener ───────────────────────────────────────────────────────
echo "[runner] Starting listener..."
# run.sh keeps the agent alive and handles self-update restarts (exit code 2).
./run.sh &
RUNNER_PID=$!
wait "${RUNNER_PID}"
