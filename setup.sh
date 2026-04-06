#!/usr/bin/env bash
set -Eeuo pipefail

# Panoptes local setup script
# Installs prerequisites, prepares local files, and boots required services.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ "${EUID}" -eq 0 ]]; then
	SUDO=""
else
	SUDO="sudo"
fi

require_cmd() {
	local cmd="$1"
	local hint="$2"
	if ! command -v "$cmd" >/dev/null 2>&1; then
		echo "Missing required command: ${cmd}. ${hint}" >&2
		exit 1
	fi
}

install_apt_prereqs() {
	echo "Installing base dependencies with apt..."
	${SUDO} apt-get update -y
	${SUDO} apt-get install -y \
		ca-certificates \
		curl \
		git \
		jq \
		make \
		docker.io \
		docker-compose-plugin
}

install_act_if_missing() {
	if command -v act >/dev/null 2>&1; then
		echo "act is already installed: $(act --version | head -n 1)"
		return
	fi

	echo "Installing act (nektos/act)..."
	require_cmd curl "Install curl first."
	require_cmd bash "Install bash first."
	curl -s https://raw.githubusercontent.com/nektos/act/master/install.sh | ${SUDO} bash -s -- -b /usr/local/bin

	if ! command -v act >/dev/null 2>&1; then
		echo "act installation failed. Please install manually: https://github.com/nektos/act" >&2
		exit 1
	fi
}

ensure_docker_ready() {
	if command -v systemctl >/dev/null 2>&1; then
		echo "Ensuring Docker daemon is running..."
		${SUDO} systemctl enable --now docker >/dev/null 2>&1 || true
	fi

	if ! ${SUDO} docker info >/dev/null 2>&1; then
		echo "Docker daemon is not reachable. Start Docker and rerun this script." >&2
		exit 1
	fi
}

prepare_workspace_files() {
	echo "Preparing local workspace folders..."
	mkdir -p "${ROOT_DIR}/.outputs" "${ROOT_DIR}/.logs" "${ROOT_DIR}/.credentials"

	if [[ ! -f "${ROOT_DIR}/local.env" ]]; then
		cat > "${ROOT_DIR}/local.env" <<'EOF'
ENVIRONMENT=local
SONAR_PROJECT_VISIBILITY=public
ZAP_API_URL=http://zap
ZAP_API_PORT=8090
SONAR_HOST_URL=http://sonarqube
SONAR_HOST_PORT=9000
EOF
		echo "Created local.env with defaults."
	fi

	if [[ ! -f "${ROOT_DIR}/.credentials/secrets.env" ]]; then
		cat > "${ROOT_DIR}/.credentials/secrets.env" <<'EOF'
SONAR_ADMIN=admin
SONAR_PASSWORD=admin
SONAR_TOKEN_ID=automation
SONAR_TOKEN=
SNYK_TOKEN=
ZAP_API_KEY=zaplocal
EOF
		echo "Created .credentials/secrets.env template. Fill tokens as needed."
	fi
}

build_and_start_services() {
	echo "Building runner image (profile: build)..."
	(cd "${ROOT_DIR}" && docker compose --profile build build runner)

	echo "Starting SonarQube and ZAP services..."
	(cd "${ROOT_DIR}" && docker compose up -d sonarqube zap)

	echo "Service status:"
	(cd "${ROOT_DIR}" && docker compose ps sonarqube zap)
}

main() {
	require_cmd apt-get "This setup script currently supports Debian/Ubuntu (apt)."
	install_apt_prereqs
	install_act_if_missing
	ensure_docker_ready
	prepare_workspace_files
	build_and_start_services

	cat <<'EOF'

Setup completed.

Recommended validation steps:
	make help
	make list
	make dotnet

If docker commands require sudo for your user, add your user to docker group and relogin:
	sudo usermod -aG docker "$USER"
EOF
}

main "$@"