"""The idempotency gate must reject changes and incomplete/failed execution."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class IdempotencyGateTests(unittest.TestCase):
    def run_gate(self, stats):
        script = Path(__file__).resolve().parents[1] / "scripts/check-idempotency.py"
        with tempfile.TemporaryDirectory() as directory:
            report = Path(directory) / "report.json"
            report.write_text(json.dumps({"stats": stats}), encoding="utf-8")
            return subprocess.run(
                [sys.executable, str(script), str(report)],
                capture_output=True, check=False,
            ).returncode

    def test_unchanged_hosts_pass(self):
        self.assertEqual(self.run_gate({"web": {"ok": 20}, "db": {"ok": 10}}), 0)

    def test_empty_inventory_fails(self):
        self.assertNotEqual(self.run_gate({}), 0)

    def test_changed_or_failed_host_fails(self):
        for field in ("changed", "failures", "unreachable", "rescued", "ignored"):
            with self.subTest(field=field):
                self.assertNotEqual(self.run_gate({"web": {}, "db": {field: 1}}), 0)


if __name__ == "__main__":
    unittest.main()
