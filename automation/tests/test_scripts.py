import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
SETUP = (SCRIPTS / "setup.sh").read_text()
CLEAN = (SCRIPTS / "clean.sh").read_text()


def section(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]


class ScriptTests(unittest.TestCase):
    def run_section(self, code, **settings):
        mocks = """
set -euo pipefail
SUDO=""
_step() { echo "$*"; }
_ok() { echo SUCCESS; }
_skip() { echo SKIPPED; }
_green() { echo "$*"; }
_yellow() { echo "$*"; }
_red() { echo "$*"; }
curl() { :; }
git() { :; }
jq() { :; }
make() { :; }
command() {
  if [ "$*" = "-v docker" ] && [ "${DOCKER_PRESENT:-1}" = 0 ]; then
    return 1
  fi
  builtin command "$@"
}
docker() {
  if [ "$*" = "compose version" ]; then
    [ "${COMPOSE_PRESENT:-0}" = 1 ]
  elif [ "$1" = compose ]; then
    echo "COMPOSE $*"
    return "${COMPOSE_EXIT:-0}"
  elif [ "$1" = info ]; then
    return "${DOCKER_INFO_EXIT:-0}"
  fi
}
apt-cache() {
  if [ "$2" = "${AVAILABLE_PACKAGE:-}" ]; then
    echo "  Candidate: 2.24.0"
  else
    echo "  Candidate: (none)"
  fi
}
apt-get() {
  echo "APT $*"
  if [ "$1" = install ]; then
    echo "APT diagnostic" >&2
    if [ "${APT_EXIT:-0}" != 0 ]; then return "$APT_EXIT"; fi
    COMPOSE_PRESENT="${COMPOSE_AFTER_INSTALL:-1}"
  fi
}
"""
        with tempfile.TemporaryDirectory() as directory:
            Path(directory, "docker-compose.yml").touch()
            return subprocess.run(
                ["bash", "-c", mocks + code],
                cwd=directory,
                env={**os.environ, **settings},
                capture_output=True,
                text=True,
            )

    def base_setup(self, **settings):
        helpers = "_apt_install()" + section(
            SETUP, "_apt_install()", "# ── 0."
        )
        base = '_step "Installing base apt dependencies"' + section(
            SETUP, '_step "Installing base apt dependencies"', "# ── 2."
        )
        return self.run_section(helpers + base, **settings)

    def test_existing_compose_v2_skips_apt(self):
        result = self.base_setup(COMPOSE_PRESENT="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("SKIPPED", result.stdout)
        self.assertNotIn("APT ", result.stdout)

    def test_distribution_compose_package(self):
        result = self.base_setup(
            DOCKER_PRESENT="0", AVAILABLE_PACKAGE="docker-compose-v2"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("docker.io docker-compose-v2", result.stdout)

    def test_official_compose_package_with_existing_docker(self):
        result = self.base_setup(AVAILABLE_PACKAGE="docker-compose-plugin")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("docker-compose-plugin", result.stdout)
        self.assertNotIn("docker.io", result.stdout)

    def test_no_candidate_reports_error_before_install(self):
        result = self.base_setup()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("No Docker Compose v2 package", result.stdout)
        self.assertNotIn("APT install", result.stdout)

    def test_apt_failure_keeps_diagnostics_and_status(self):
        result = self.base_setup(
            AVAILABLE_PACKAGE="docker-compose-v2", APT_EXIT="100"
        )
        self.assertEqual(result.returncode, 100)
        self.assertIn("APT diagnostic", result.stderr)
        self.assertNotIn("SUCCESS", result.stdout)

    def test_install_requires_working_compose(self):
        result = self.base_setup(
            AVAILABLE_PACKAGE="docker-compose-v2", COMPOSE_AFTER_INSTALL="0"
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not usable after installation", result.stdout)
        self.assertNotIn("SUCCESS", result.stdout)

    def test_docker_permission_failure_stops_setup(self):
        daemon = '_step "Ensuring Docker daemon is running"' + section(
            SETUP, '_step "Ensuring Docker daemon is running"', "# ── 9."
        )
        result = self.run_section(
            "systemctl() { :; }\n" + daemon, DOCKER_INFO_EXIT="1"
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not reachable by the current user", result.stdout)
        self.assertNotIn("Docker daemon is up", result.stdout)

    def test_sudo_only_docker_access_reports_remediation(self):
        daemon = '_step "Ensuring Docker daemon is running"' + section(
            SETUP, '_step "Ensuring Docker daemon is running"', "# ── 9."
        )
        result = self.run_section(
            'SUDO=sudo\nsudo() { return 0; }\nsystemctl() { :; }\n' + daemon,
            DOCKER_INFO_EXIT="1",
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("sudo usermod -aG docker", result.stdout)
        self.assertIn("root-level privileges", result.stdout)
        self.assertNotIn("Docker daemon is up", result.stdout)

    def test_compose_cleanup_success_and_failure(self):
        cleanup = section(
            CLEAN, '_step "Stopping Compose services"', "# ── Self-hosted"
        )
        for volumes, status in [("0", "0"), ("1", "0"), ("1", "1")]:
            with self.subTest(volumes=volumes, status=status):
                result = self.run_section(
                    f"DO_VOLUMES={volumes}\nERRORS=0\n"
                    + cleanup
                    + '\necho "ERRORS=$ERRORS"\n',
                    COMPOSE_EXIT=status,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"ERRORS={status}", result.stdout)
                self.assertEqual("SUCCESS" in result.stdout, status == "0")
                self.assertEqual(" -v" in result.stdout, volumes == "1")


class DockerCredentialTests(unittest.TestCase):
    def prepare_config(self, config, *, use_default=False, exit_status=0):
        helper = "_prepare_docker_config()" + section(
            SETUP, "_prepare_docker_config()", "# ── 0."
        )
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            config_dir = home / (".docker" if use_default else "custom docker")
            config_dir.mkdir()
            config_file = config_dir / "config.json"
            if config is not None:
                config_file.write_text(config)
            for name in ("contexts", "cli-plugins", "buildx", ".metadata"):
                (config_dir / name).mkdir()
            env = {**os.environ, "HOME": directory}
            env.pop("DOCKER_CONFIG", None)
            if not use_default:
                env["DOCKER_CONFIG"] = str(config_dir)
            code = """
set -euo pipefail
_yellow() { echo "$*"; }
_red() { echo "$*" >&2; }
command() {
  case "$2" in
    docker-credential-working) return 0 ;;
    docker-credential-*) return 1 ;;
  esac
  builtin command "$@"
}
"""
            code += helper + """
_prepare_docker_config
active="${DOCKER_CONFIG:-$HOME/.docker}"
echo "CONFIG_PATH=$active"
if [ -f "$active/config.json" ]; then
  printf 'CONFIG_JSON='
  jq -c . "$active/config.json"
fi
for name in contexts cli-plugins buildx .metadata; do
  test -d "$active/$name"
done
"""
            result = subprocess.run(
                ["bash", "-c", code + f"\nexit {exit_status}\n"],
                env=env,
                capture_output=True,
                text=True,
            )
            if config is not None:
                self.assertEqual(config_file.read_text(), config)
            else:
                self.assertFalse(config_file.exists())
            paths = [
                line.removeprefix("CONFIG_PATH=")
                for line in result.stdout.splitlines()
                if line.startswith("CONFIG_PATH=")
            ]
            if paths:
                active = Path(paths[0])
                if active != config_dir:
                    self.assertFalse(active.exists(), "Temporary config leaked")
                else:
                    self.assertTrue(active.is_dir())
            return result

    def config_output(self, result):
        return json.loads(next(
            line.removeprefix("CONFIG_JSON=")
            for line in result.stdout.splitlines()
            if line.startswith("CONFIG_JSON=")
        ))

    def test_missing_desktop_store_is_ignored_for_setup_only(self):
        config = {
            "credsStore": "desktop.exe",
            "auths": {"registry.example": {"auth": "test-auth"}},
            "currentContext": "custom",
            "plugins": {"buildx": {"enabled": True}},
        }
        for use_default in (False, True):
            with self.subTest(use_default=use_default):
                result = self.prepare_config(
                    json.dumps(config), use_default=use_default
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(
                    self.config_output(result),
                    {key: value for key, value in config.items()
                     if key != "credsStore"},
                )
                self.assertIn("Missing docker-credential-desktop.exe", result.stdout)
                self.assertIn("Original Docker config unchanged", result.stdout)

    def test_only_unavailable_registry_helpers_are_removed(self):
        result = self.prepare_config(json.dumps({
            "credsStore": "working",
            "credHelpers": {
                "private.example": "working",
                "docker.io": "desktop.exe",
            },
        }))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.config_output(result), {
            "credsStore": "working",
            "credHelpers": {"private.example": "working"},
        })

    def test_working_or_absent_helpers_leave_config_untouched(self):
        for config in (None, {}, {"credsStore": "working"},
                       {"credHelpers": {"private.example": "working"}}):
            with self.subTest(config=config):
                result = self.prepare_config(
                    None if config is None else json.dumps(config)
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertNotIn("Missing docker-credential-", result.stdout)
                self.assertIn("/custom docker\n", result.stdout)

    def test_invalid_config_stops_setup(self):
        for config in ("{", "[]", '{"credsStore": 42}',
                       '{"credHelpers": []}', '{"credHelpers": {"host": 42}}'):
            with self.subTest(config=config):
                result = self.prepare_config(config)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Invalid Docker credential configuration", result.stderr)
                self.assertNotIn("CONFIG_PATH=", result.stdout)

    def test_temporary_config_is_cleaned_on_build_failure(self):
        result = self.prepare_config('{"credsStore":"desktop.exe"}', exit_status=17)
        self.assertEqual(result.returncode, 17, result.stderr)
        self.assertIn("CONFIG_PATH=", result.stdout)


if __name__ == "__main__":
    unittest.main()
