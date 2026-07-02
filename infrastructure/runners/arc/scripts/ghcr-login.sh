#!/usr/bin/env bash
# ghcr-login.sh
# Generates a GitHub App installation token and logs Docker into ghcr.io.
# Reads credentials from a secrets.tfvars file (HCL format).
#
# Usage:
#   source scripts/ghcr-login.sh [secrets_file]
#
# Arguments:
#   $1  Path to secrets.tfvars (default: secrets.tfvars in same dir as this script)
#
# Outputs:
#   - Logs Docker into ghcr.io
#   - Exports GHCR_TOKEN (installation access token)
#
# Dependencies: openssl, curl, jq, python3 (for RSA signing)
set -euo pipefail

SECRETS_FILE="${1:-$(dirname "$0")/../secrets.tfvars}"
SECRETS_FILE="$(realpath "$SECRETS_FILE")"

log() { echo "[ghcr-login] $*"; }

[ -f "$SECRETS_FILE" ] || { log "ERROR: secrets file not found: $SECRETS_FILE"; exit 1; }

# ── Extract credentials ───────────────────────────────────────────────────────
APP_ID=$(grep -oP 'github_app_id\s*=\s*"\K[^"]+' "$SECRETS_FILE" | head -1)
INST_ID=$(grep -oP 'github_app_installation_id\s*=\s*"\K[^"]+' "$SECRETS_FILE")
PEM=$(awk '/BEGIN RSA PRIVATE KEY/,/END RSA PRIVATE KEY/' "$SECRETS_FILE" | sed 's/^[[:space:]]*//')

[ -n "$APP_ID" ]  || { log "ERROR: github_app_id not found in $SECRETS_FILE"; exit 1; }
[ -n "$INST_ID" ] || { log "ERROR: github_app_installation_id not found in $SECRETS_FILE"; exit 1; }
[ -n "$PEM" ]     || { log "ERROR: github_app_private_key PEM not found in $SECRETS_FILE"; exit 1; }

log "Using App ID: $APP_ID  Installation: $INST_ID"

# ── Generate JWT via Python (avoids shell base64/quoting issues) ──────────────
PEM_FILE=$(mktemp --suffix=.pem)
chmod 600 "$PEM_FILE"  # lock down before writing — mktemp honours umask which may be world-readable
printf '%s\n' "$PEM" > "$PEM_FILE"
trap 'rm -f "$PEM_FILE"' EXIT

JWT=$(python3 - "$APP_ID" "$PEM_FILE" <<'PYEOF'
import sys, json, time, base64, subprocess

app_id  = sys.argv[1]
pem_file = sys.argv[2]

now = int(time.time())
header  = base64.urlsafe_b64encode(json.dumps({"alg":"RS256","typ":"JWT"}).encode()).rstrip(b"=").decode()
payload = base64.urlsafe_b64encode(json.dumps({"iat":now-60,"exp":now+540,"iss":app_id}).encode()).rstrip(b"=").decode()
msg = f"{header}.{payload}"
sig_raw = subprocess.check_output(["openssl","dgst","-binary","-sha256","-sign",pem_file], input=msg.encode())
sig = base64.urlsafe_b64encode(sig_raw).rstrip(b"=").decode()
print(f"{msg}.{sig}")
PYEOF
)

# ── Exchange JWT for installation access token ────────────────────────────────
log "Requesting installation access token..."
TOKEN_RESP=$(curl -fsSL -X POST \
  -H "Authorization: Bearer $JWT" \
  -H "Accept: application/vnd.github+json" \
  "https://api.github.com/app/installations/${INST_ID}/access_tokens")

GHCR_TOKEN=$(echo "$TOKEN_RESP" | jq -r '.token // empty')
[ -n "$GHCR_TOKEN" ] || {
  log "ERROR: Failed to get installation token"
  echo "$TOKEN_RESP" | jq -r '.message // .' 2>/dev/null || echo "$TOKEN_RESP"
  exit 1
}

# ── Log in to ghcr.io ─────────────────────────────────────────────────────────
log "Logging into ghcr.io..."
echo "$GHCR_TOKEN" | docker login ghcr.io -u x-access-token --password-stdin
export GHCR_TOKEN
log "Done. GHCR_TOKEN exported."
