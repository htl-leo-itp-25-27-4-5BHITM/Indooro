#!/usr/bin/env python3
"""Static checks for the local dev stack (docker-compose.dev.yml, scripts/dev/stack.sh, docs/guides/LOCAL_STACK.md).

Standard library only, no Docker needed (the optional compose check is skipped without docker).
Run from the repository root:  python3 -m unittest scripts.dev.test_stack_files -v
"""
import os
import re
import shutil
import stat
import subprocess
import tempfile
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
COMPOSE_DEV = os.path.join(ROOT, "docker-compose.dev.yml")
STACK_SH = os.path.join(ROOT, "scripts", "dev", "stack.sh")
DOC = os.path.join(ROOT, "docs", "guides", "LOCAL_STACK.md")
ENV_EXAMPLE = os.path.join(ROOT, ".env.example")

SENSITIVE_ASSIGN = re.compile(r"\b[A-Za-z_]*(PASSWORD|SECRET|TOKEN)[A-Za-z_]*\s*[:=]\s*(?P<value>.*)$")
LONG_TOKEN = re.compile(r"[A-Fa-f0-9]{20,}|[A-Za-z0-9+=]{32,}")


def read_lines(path):
    with open(path, encoding="utf-8") as handle:
        return handle.read().splitlines()


def is_reference(value):
    value = value.strip().strip("\"'")
    return value == "" or value.startswith(("$", "%s"))


def clean_env(**extra):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("DB_", "KC_", "OIDC_", "STACK_"))}
    env.update(extra)
    return env


class SecretFreeFiles(unittest.TestCase):
    def test_files_exist(self):
        for path in (COMPOSE_DEV, STACK_SH):
            self.assertTrue(os.path.isfile(path), path)

    def test_no_literal_secret_values(self):
        for path in (COMPOSE_DEV, STACK_SH):
            for number, line in enumerate(read_lines(path), 1):
                if line.lstrip().startswith("#"):
                    continue
                match = SENSITIVE_ASSIGN.search(line)
                if match and not is_reference(match.group("value")):
                    self.fail("%s:%d literal value for a password/secret/token key" % (path, number))
                if "image:" in line or "@sha256:" in line:
                    continue
                if LONG_TOKEN.search(line):
                    self.fail("%s:%d contains a long token-like string" % (path, number))

    def test_scan_catches_a_literal(self):
        match = SENSITIVE_ASSIGN.search("      POSTGRES_PASSWORD: hunter2hunter2")
        self.assertFalse(is_reference(match.group("value")))
        match = SENSITIVE_ASSIGN.search("      POSTGRES_PASSWORD: ${DB_PASSWORD:?Siehe .env.example}")
        self.assertTrue(is_reference(match.group("value")))


class ComposeOverride(unittest.TestCase):
    def test_ports_bound_to_loopback(self):
        ports = []
        in_ports = False
        for line in read_lines(COMPOSE_DEV):
            stripped = line.strip()
            if stripped.startswith("#"):
                continue
            if stripped == "ports:":
                in_ports = True
                continue
            if in_ports and stripped.startswith("- "):
                ports.append(stripped[2:].strip().strip("\"'"))
            elif stripped:
                in_ports = False
        self.assertTrue(ports, "no ports found")
        for port in ports:
            self.assertTrue(port.startswith("127.0.0.1:"), port)
        self.assertTrue(any("${STACK_PG_PORT:-5432}" in p for p in ports))

    @unittest.skipUnless(shutil.which("docker"), "docker not installed")
    def test_compose_config_valid(self):
        dummy = {name: "dummy-value" for name in (
            "KC_BOOTSTRAP_ADMIN_PASSWORD", "KC_ADMIN_WEB_CLIENT_SECRET", "KC_DEMO_ADMIN_PASSWORD",
            "KC_DEMO_REGION_PASSWORD", "KC_DEMO_STORE_PASSWORD", "KC_DEMO_VIEWER_PASSWORD", "DB_PASSWORD")}
        result = subprocess.run(
            ["docker", "compose", "-p", "indooro-dev", "-f", "docker-compose.yml", "-f", "docker-compose.dev.yml",
             "config", "-q"], cwd=ROOT, env=clean_env(**dummy), capture_output=True, text=True)
        if result.returncode != 0 and "docker daemon" in result.stderr.lower():
            self.skipTest("docker not usable")
        self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(shutil.which("docker"), "docker not installed")
    def test_base_compose_config_valid_alone(self):
        """Scenario 'Base compose file still works alone': docker compose config -q with only docker-compose.yml."""
        dummy = {name: "dummy-value" for name in (
            "KC_BOOTSTRAP_ADMIN_PASSWORD", "KC_ADMIN_WEB_CLIENT_SECRET", "KC_DEMO_ADMIN_PASSWORD",
            "KC_DEMO_REGION_PASSWORD", "KC_DEMO_STORE_PASSWORD", "KC_DEMO_VIEWER_PASSWORD")}
        result = subprocess.run(
            ["docker", "compose", "-f", "docker-compose.yml", "config", "-q"],
            cwd=ROOT, env=clean_env(**dummy), capture_output=True, text=True)
        if result.returncode != 0 and "docker daemon" in result.stderr.lower():
            self.skipTest("docker not usable")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_base_compose_has_no_dev_override_content(self):
        """The dev override is additive: the base file does not define its postgres service or its port variable."""
        text = "\n".join(read_lines(os.path.join(ROOT, "docker-compose.yml")))
        self.assertNotIn("STACK_PG_PORT", text)
        self.assertNotRegex(text, r"(?m)^  postgres:")


class RepositoryHygiene(unittest.TestCase):
    def test_env_is_ignored(self):
        result = subprocess.run(["git", "check-ignore", "-q", ".env"], cwd=ROOT)
        self.assertEqual(result.returncode, 0)

    def test_env_example_has_only_placeholders(self):
        for line in read_lines(ENV_EXAMPLE):
            if line.startswith("#") or "=" not in line:
                continue
            name, value = line.split("=", 1)
            if re.search(r"PASSWORD|SECRET", name):
                self.assertTrue(value.startswith("change-me-"), name)


class StackScript(unittest.TestCase):
    def run_stack(self, *args, cwd=None, script=STACK_SH, env=None):
        return subprocess.run(["bash", script, *args], cwd=cwd or ROOT, env=env or clean_env(),
                              capture_output=True, text=True, timeout=60)

    def test_syntax_and_mode(self):
        self.assertEqual(subprocess.run(["bash", "-n", STACK_SH]).returncode, 0)
        self.assertTrue(os.stat(STACK_SH).st_mode & stat.S_IXUSR, "stack.sh is not executable")
        self.assertNotIn("set -x", "\n".join(read_lines(STACK_SH)))

    def test_usage_exit_code(self):
        for args in ((), ("frobnicate",)):
            result = self.run_stack(*args)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn("Aufruf", result.stdout + result.stderr)

    def test_reset_needs_confirmation(self):
        # a fake docker that records calls proves that nothing is executed
        with tempfile.TemporaryDirectory() as tmp:
            log = os.path.join(tmp, "calls.log")
            fake = os.path.join(tmp, "docker")
            with open(fake, "w") as handle:
                handle.write('#!/bin/sh\necho "$@" >> "%s"\n' % log)
            os.chmod(fake, 0o755)
            env = clean_env(PATH=tmp + os.pathsep + os.environ["PATH"])
            result = self.run_stack("reset", env=env)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertFalse(os.path.exists(log))

    def make_tree(self, tmp):
        os.makedirs(os.path.join(tmp, "scripts", "dev"))
        shutil.copy(ENV_EXAMPLE, os.path.join(tmp, ".env.example"))
        script = os.path.join(tmp, "scripts", "dev", "stack.sh")
        shutil.copy(STACK_SH, script)
        return script


    def fake_bin(self, tmp, docker_exit=0, curl_out="000"):
        """Fake docker/curl recording calls, so stack.sh runs without Docker or network."""
        log = os.path.join(tmp, "calls.log")
        for name, body in (("docker", 'echo "docker $@" >> "%s"\nexit %d\n' % (log, docker_exit)),
                           ("curl", 'echo "curl $@" >> "%s"\nprintf %s\n' % (log, curl_out))):
            path = os.path.join(tmp, name)
            with open(path, "w") as handle:
                handle.write("#!/bin/sh\n" + body)
            os.chmod(path, 0o755)
        return log, clean_env(PATH=tmp + os.pathsep + os.environ["PATH"])

    def test_reset_yes_and_down_scope_to_project(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = self.make_tree(tmp)
            open(os.path.join(tmp, ".env"), "w").close()
            log, env = self.fake_bin(tmp)
            self.assertEqual(self.run_stack("down", script=script, cwd=tmp, env=env).returncode, 0)
            self.assertEqual(self.run_stack("reset", "--yes", script=script, cwd=tmp, env=env).returncode, 0)
            calls = read_lines(log)
            self.assertEqual(len(calls), 2, calls)
            for call in calls:
                self.assertIn("compose -p indooro-dev -f docker-compose.yml -f docker-compose.dev.yml", call)
            self.assertNotIn(" -v", calls[0])
            self.assertTrue(calls[1].endswith("down -v --remove-orphans"), calls[1])

    def test_seed_without_backend_exits_1_and_skips_seed_script(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = self.make_tree(tmp)
            open(os.path.join(tmp, ".env"), "w").close()
            marker = os.path.join(tmp, "seed_ran")
            seed = os.path.join(tmp, "fake_seed.py")
            with open(seed, "w") as handle:
                handle.write("open(%r, 'w').close()\n" % marker)
            _, env = self.fake_bin(tmp)
            env["STACK_SEED_SCRIPT"] = seed
            result = self.run_stack("seed", script=script, cwd=tmp, env=env)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn("stack.sh backend", result.stderr)
            self.assertFalse(os.path.exists(marker))

    def test_up_timeout_names_service_and_log_command(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = self.make_tree(tmp)
            _, env = self.fake_bin(tmp)  # docker succeeds (postgres ready), curl answers 000 (Keycloak never ready)
            env["STACK_WAIT_SECONDS"] = "0"
            result = self.run_stack("up", script=script, cwd=tmp, env=env)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn("Keycloak", result.stderr)
            self.assertIn("docker compose -p indooro-dev logs keycloak", result.stderr)

    def test_status_exit_code_follows_services(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = self.make_tree(tmp)
            open(os.path.join(tmp, ".env"), "w").close()
            _, env = self.fake_bin(tmp)
            result = self.run_stack("status", script=script, cwd=tmp, env=env)
            self.assertEqual(result.returncode, 1)
            self.assertEqual(len(result.stdout.strip().splitlines()), 3)
            self.assertIn("keycloak", result.stdout)

    @staticmethod
    def parse_env(path):
        values = {}
        for line in read_lines(path):
            if line and not line.startswith("#") and "=" in line:
                name, value = line.split("=", 1)
                values[name] = value
        return values

    def test_init_generates_env(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = self.make_tree(tmp)
            result = self.run_stack("init", script=script, cwd=tmp)
            self.assertEqual(result.returncode, 0, result.stderr)
            env_path = os.path.join(tmp, ".env")
            self.assertEqual(stat.S_IMODE(os.stat(env_path).st_mode), 0o600)
            values = self.parse_env(env_path)
            example = self.parse_env(ENV_EXAMPLE)
            self.assertEqual(set(values), set(example))
            self.assertEqual(values["OIDC_CLIENT_SECRET"], values["KC_ADMIN_WEB_CLIENT_SECRET"])
            self.assertEqual(values["KC_BOOTSTRAP_ADMIN_USERNAME"], "admin")
            output = result.stdout + result.stderr
            generated = [v for k, v in values.items() if re.search("PASSWORD|SECRET", k)]
            self.assertEqual(len([v for v in generated if re.fullmatch("[0-9a-f]{32}", v)]), len(generated))
            self.assertEqual(len(set(generated)), len(generated) - 1)  # only the client secret repeats
            for value in generated:
                self.assertNotIn(value, output)
            self.assertIn("DB_PASSWORD", output)

    def test_init_keeps_existing_env(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = self.make_tree(tmp)
            env_path = os.path.join(tmp, ".env")
            with open(env_path, "w") as handle:
                handle.write("DB_PASSWORD=custom-local-value\n")
            with open(env_path, "rb") as handle:
                before = handle.read()
            result = self.run_stack("init", script=script, cwd=tmp)
            self.assertEqual(result.returncode, 0, result.stderr)
            with open(env_path, "rb") as handle:
                self.assertEqual(handle.read(), before)
            self.assertIn("vorhanden", result.stdout)
            self.assertNotIn("custom-local-value", result.stdout + result.stderr)


class Documentation(unittest.TestCase):
    def test_doc_paths_exist(self):
        text = "\n".join(read_lines(DOC))
        tokens = re.findall(r"`([^`\s]+)`", text)
        checked = 0
        for token in tokens:
            if token.startswith(("scripts/", "docs/", "keycloak/", "backend/", "docker-compose")):
                path = token.rstrip("/.,:;")
                self.assertTrue(os.path.exists(os.path.join(ROOT, path)), token)
                checked += 1
        self.assertGreater(checked, 5)

    def test_doc_has_no_env_values(self):
        text = "\n".join(read_lines(DOC))
        for line in read_lines(ENV_EXAMPLE):
            if line.startswith("#") or "=" not in line:
                continue
            value = line.split("=", 1)[1]
            if value.startswith("change-me-") or value == "admin" or not value:
                continue
            self.assertNotIn(value, text)
        self.assertNotRegex(text, r"(?i)(password|secret)\s*[:=]\s*[0-9a-f]{16,}")

    def test_doc_mentions_required_items(self):
        text = "\n".join(read_lines(DOC))
        for needle in ("5432", "8180", "9200", "9600", "5601", "8080", "indooro-admin", "indooro-region",
                       "indooro-store", "synthetisch", "EP-72"):
            self.assertIn(needle, text)


if __name__ == "__main__":
    unittest.main()
