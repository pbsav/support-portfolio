#!/usr/bin/env python3
"""Require successful JSON callback output with zero changes on every host."""
import json
import sys
from pathlib import Path

if len(sys.argv) != 2:
    raise SystemExit("usage: check-idempotency.py artifacts/second-run.json")
result = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
stats = result.get("stats", {})
if not stats:
    raise SystemExit("FAIL: no host stats (empty inventory or wrong callback)")
bad = {
    host: values for host, values in stats.items()
    if any(values.get(key, 0) for key in ("changed", "failures", "unreachable", "rescued", "ignored"))
}
if bad:
    raise SystemExit("FAIL: " + json.dumps(bad))
print("PASS: zero changes/failures/unreachable/rescued/ignored on " + ", ".join(stats))
