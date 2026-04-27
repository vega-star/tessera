#!/usr/bin/env bash
set -euo pipefail

# Patch the kubeconfig: copy the read-only mounted file to a writable location
# and rewrite the 127.0.0.1 loopback address to the kind control-plane container
# hostname, which is reachable over the shared kind Docker network.
KUBECONFIG_SOURCE="${KUBECONFIG:-}"
PATCHED=/tmp/kubeconfig

if [[ -n "$KUBECONFIG_SOURCE" && -f "$KUBECONFIG_SOURCE" ]]; then
  cp "$KUBECONFIG_SOURCE" "$PATCHED"
  chmod 600 "$PATCHED"
  sed -i 's|https://127\.0\.0\.1:[0-9]*|https://panoptes-local-control-plane:6443|g' "$PATCHED"
  export KUBECONFIG="$PATCHED"
fi

# Install ArgoCD into the cluster if not already present.
echo "[argocd-init] Checking ArgoCD installation..."
if ! kubectl get namespace argocd &>/dev/null; then
  echo "[argocd-init] Creating argocd namespace..."
  kubectl create namespace argocd
fi

if ! kubectl get deployment argocd-server -n argocd &>/dev/null; then
  echo "[argocd-init] Applying ArgoCD manifests..."
  kubectl apply -n argocd -f /argocd-install.yaml
fi

# Run the server in insecure (HTTP) mode so the browser can reach it without
# the self-signed certificate. We must replicate the full tini entrypoint
# (ArgoCD's ENTRYPOINT is `tini -- argocd-server`) and pass --insecure as a
# positional trailing argument. Setting args: null ensures no leftover CMD values
# from previous container starts interfere with tini's argument parsing.
# Note: v3.3.x uses /usr/bin/tini; newer releases may differ.
echo "[argocd-init] Patching argocd-server to run in insecure mode..."
TINI_PATH=$(kubectl exec deploy/argocd-server -n argocd -- sh -c 'command -v tini || echo /usr/bin/tini' 2>/dev/null || echo '/usr/bin/tini')
kubectl patch deployment argocd-server -n argocd --type=strategic \
  -p="{\"spec\":{\"template\":{\"spec\":{\"containers\":[{\"name\":\"argocd-server\",\"command\":[\"${TINI_PATH}\",\"--\",\"/usr/local/bin/argocd-server\",\"--insecure\"],\"args\":null}]}}}}" 2>/dev/null || true

# Wait for the server deployment to become available.
echo "[argocd-init] Waiting for argocd-server rollout..."
kubectl rollout status deployment/argocd-server -n argocd --timeout=120s

# Port-forward the ArgoCD HTTP port to 0.0.0.0:8080. Restart on failure
# (e.g. after a pod restart) so the forwarding stays alive indefinitely.
echo "[argocd-init] Forwarding argocd-server:80 -> 0.0.0.0:8080"
while true; do
  kubectl port-forward svc/argocd-server -n argocd \
    --address 0.0.0.0,:: 8080:80 || true
  echo "[argocd-init] Port-forward exited, retrying in 5s..."
  sleep 5
done
