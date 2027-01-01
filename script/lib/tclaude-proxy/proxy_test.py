from datetime import date
import fcntl
import json
import os
from pathlib import Path
import tempfile
import subprocess
import shutil
import plistlib
import sys
import unittest


PROXY_SCRIPT = Path(__file__).resolve().parents[2] / "tclaude-proxy"


class ProxyCliTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.bin = self.home / "bin"
        self.bin.mkdir()
        for command in ("cat", "chmod", "date", "dirname", "grep", "head", "id", "ls", "mkdir", "rm", "sed", "tail"):
            (self.bin / command).symlink_to(shutil.which(command))
        (self.bin / "python3").symlink_to(sys.executable)
        self.env = {**os.environ, "HOME": str(self.home), "PATH": str(self.bin),
                    "PI_CODING_AGENT_DIR": str(self.home / "pi")}
        self.command("curl", 'echo \'{"ok":true}\'')
        self.command("tclaude", 'echo "$*" >> "$HOME/tclaude.calls"')
        self.command("brew", 'echo /opt/homebrew')
        self.command("launchctl", 'echo "$*" >> "$HOME/launchctl.calls"')
        self.script = PROXY_SCRIPT

    def command(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/bash\nset -eu\n" + body + "\n")
        path.chmod(0o755)

    def run_cli(self, *args):
        return subprocess.run(["/bin/bash", str(self.script), *args], env=self.env,
                              capture_output=True, text=True, timeout=10)

    def test_tclaude_metadata_commands_preserve_output(self):
        meta = self.home / ".tclaude/tcli/daemon/metadata.json"
        meta.parent.mkdir(parents=True)
        meta.write_text('{"url":"http://127.0.0.1:4000","port":4000,"pid":10}')
        for args, expected in [(("url",), "http://127.0.0.1:4000"),
                               (("port",), "4000"),
                               (("env",), 'export ANTHROPIC_BASE_URL="http://127.0.0.1:4000"\nexport ANTHROPIC_AUTH_TOKEN="placeholder"')]:
            result = self.run_cli(*args)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.strip(), expected)

    def test_legacy_agent_entry_delegates_help_without_dependencies(self):
        (self.bin / "curl").unlink()
        (self.bin / "python3").unlink()
        result = subprocess.run(["/bin/bash", str(self.script.with_name("tclaude-proxy-agent.sh")), "--help"],
                                env=self.env, capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("tclaude-proxy agent install", result.stdout)

    def test_entry_works_from_path_containing_spaces(self):
        copied_script = self.home / "dotfiles copy/script"
        copied_script.mkdir(parents=True)
        shutil.copy2(self.script, copied_script / "tclaude-proxy")
        shutil.copytree(PROXY_SCRIPT.parent / "lib/tclaude-proxy", copied_script / "lib/tclaude-proxy")
        self.script = copied_script / "tclaude-proxy"
        result = self.run_cli("--help")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("tclaude-proxy start", result.stdout)

    def test_help_prioritizes_start_and_agent_commands(self):
        # Help must work even without gateway dependencies.
        (self.bin / "curl").unlink()
        (self.bin / "python3").unlink()
        result = self.run_cli("--help")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("tclaude-proxy start", result.stdout)
        self.assertIn("tclaude-proxy agent install", result.stdout)
        self.assertIn("tclaude-proxy logs", result.stdout)
        self.assertLess(result.stdout.index("start"), result.stdout.index("sync-ccswitch"))

    def test_ensure_refreshes_existing_pi_provider_only(self):
        meta = self.home / ".tclaude/tcli/daemon/metadata.json"
        meta.parent.mkdir(parents=True)
        meta.write_text('{"url":"http://127.0.0.1:4000","port":4000,"pid":10}')
        self.command("curl", 'case "$*" in *"/v1/models"*) '
                     'echo \'{"data":[{"id":"claude-test[1m]"}]}\' ;; '
                     '*) echo \'{"ok":true}\' ;; esac')

        # No models.json yet: the launchd refresh must not create one.
        result = self.run_cli("ensure", "tclaude")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.home / "pi/models.json").exists())

        pi_dir = self.home / "pi"
        pi_dir.mkdir()
        models_file = pi_dir / "models.json"
        models_file.write_text(json.dumps({"providers": {
            "other": {"models": []},
            "tclaude": {"baseUrl": "http://127.0.0.1:3999", "models": []},
        }}))
        result = self.run_cli("ensure", "tclaude")
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads(models_file.read_text())
        provider = data["providers"]["tclaude"]
        self.assertEqual(provider["baseUrl"], "http://127.0.0.1:4000")
        self.assertEqual([model["id"] for model in provider["models"]],
                         ["claude-test[1m]"])
        self.assertEqual(data["providers"]["other"], {"models": []})
        self.assertTrue((pi_dir / "models.json.bak").exists())

        # Already in step: a second tick must not rewrite (or re-back-up) the file.
        before = models_file.stat().st_mtime_ns
        result = self.run_cli("ensure", "tclaude")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(models_file.stat().st_mtime_ns, before)
        self.assertNotIn("NOOP", result.stdout)

    def test_start_and_ensure_share_gateway_behavior(self):
        meta = self.home / ".tclaude/tcli/daemon/metadata.json"
        meta.parent.mkdir(parents=True)
        meta.write_text('{"url":"http://127.0.0.1:4000","port":4000,"pid":10}')
        for args in [("start",), ("start", "tclaude"), ("ensure",), ("ensure", "tclaude")]:
            result = self.run_cli(*args)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("already healthy", result.stdout)
        self.assertFalse((self.home / "tclaude.calls").exists())
        self.assertNotEqual(self.run_cli("start", "unknown").returncode, 0)
        self.assertNotEqual(self.run_cli("start", "tclaude", "extra").returncode, 0)

    def test_agent_install_status_and_uninstall_preserve_launchd_contract(self):
        result = self.run_cli("agent", "install")
        self.assertEqual(result.returncode, 0, result.stderr)
        plist = self.home / "Library/LaunchAgents/com.kyden.tclaude-proxy.plist"
        self.assertIn('-//Apple//DTD PLIST 1.0//EN', plist.read_text())
        with plist.open("rb") as stream:
            job = plistlib.load(stream)
        self.assertEqual(job["Label"], "com.kyden.tclaude-proxy")
        self.assertEqual(job["ProgramArguments"], [str(self.script.resolve()), "ensure"])
        self.assertEqual(job["StartInterval"], 300)
        self.assertTrue(job["RunAtLoad"])
        self.assertTrue(job["AbandonProcessGroup"])
        self.assertEqual(job["EnvironmentVariables"]["HOME"], str(self.home))
        self.assertIn("agent status", result.stdout)
        self.assertEqual(self.run_cli("agent", "status").returncode, 0)
        self.assertNotEqual(self.run_cli("agent", "invalid").returncode, 0)
        self.assertNotEqual(self.run_cli("agent", "install", "extra").returncode, 0)
        result = self.run_cli("agent", "uninstall")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(plist.exists())
        self.assertFalse((self.home / "tclaude.calls").exists())
        calls = (self.home / "launchctl.calls").read_text()
        self.assertIn("bootstrap gui/", calls)
        self.assertIn("bootout gui/", calls)

    def test_logs_include_daemon_and_agent_logs_and_redact_credentials(self):
        paths = [self.home / ".tclaude/logs/agent/agent.log",
                 self.home / ".tclaude/logs/agent/agent.err.log",
                 self.home / ".tclaude/logs/tclaude" / date.today().isoformat() / "gateway.log"]
        for index, path in enumerate(paths):
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(f'gateway-log-{index}\nAuthorization: Bearer private-value\nCookie: session=private-cookie\n{{"token":"private-token"}}\n')
        result = self.run_cli("logs")
        self.assertEqual(result.returncode, 0, result.stderr)
        for index in range(3):
            self.assertIn(f"gateway-log-{index}", result.stdout)
        for secret in ("private-value", "private-cookie", "private-token"):
            self.assertNotIn(secret, result.stdout)
        self.assertIn("[REDACTED]", result.stdout)

    def test_logs_redact_json_headers_and_gateway_assignments(self):
        path = self.home / ".tclaude/logs/tclaude" / date.today().isoformat() / "gateway.log"
        path.parent.mkdir(parents=True)
        path.write_text('request headers {"Authorization":"Bearer json-secret","Cookie":"session=json-cookie","x-api-key":"json-key"}\n'
                        'experimental_bearer_token = "assignment-secret"\n'
                        'token=bare-secret\n'
                        "headers {'Cookie': 'session=dict-cookie', 'x-api-key': 'dict-key'}\n")
        result = self.run_cli("logs")
        self.assertEqual(result.returncode, 0, result.stderr)
        for secret in ("json-secret", "json-cookie", "json-key", "assignment-secret", "bare-secret", "dict-cookie", "dict-key"):
            self.assertNotIn(secret, result.stdout)
        self.assertIn("[REDACTED]", result.stdout)


if __name__ == "__main__":
    unittest.main()
