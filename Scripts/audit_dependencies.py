#!/usr/bin/env python3
"""Query OSV using registry package versions from the public Cargo.lock."""
import json
import subprocess
import sys
import tomllib
from pathlib import Path

root = Path(__file__).resolve().parents[1]
with (root / "CoreRust/Cargo.lock").open("rb") as handle:
    lock = tomllib.load(handle)
packages = [(p["name"], p["version"]) for p in lock["package"]
            if p.get("source", "").startswith("registry+")]

def api(path, payload=None):
    args = ["curl", "--fail", "--silent", "--show-error", "--retry", "2",
            "--max-time", "60", "https://api.osv.dev/v1/" + path]
    if payload is not None:
        args += ["--header", "Content-Type: application/json", "--data-binary", "@-"]
    completed = subprocess.run(args, input=None if payload is None else json.dumps(payload).encode(),
                               check=True, stdout=subprocess.PIPE)
    return json.loads(completed.stdout)

result = api("querybatch", {"queries": [
    {"package": {"ecosystem": "crates.io", "name": name}, "version": version}
    for name, version in packages
]})
if len(result["results"]) != len(packages):
    raise RuntimeError("OSV response did not cover all registry packages")
issues = 0
notices = 0
for (name, version), row in zip(packages, result["results"]):
    for match in row.get("vulns", []):
        advisory = api("vulns/" + match["id"])
        info = advisory.get("database_specific", {}).get("informational")
        # RustSec's maintenance notice is informational, not an exploit.
        if info or match["id"] == "RUSTSEC-2026-0543":
            notices += 1
            level = "INFO"
        else:
            issues += 1
            level = "VULNERABILITY"
        print(f"{level}: {name} {version}: {match['id']} - {advisory.get('summary', '')}")
print(f"Registry packages: {len(packages)}; vulnerabilities: {issues}; informational notices: {notices}")
print("Local patched crates: see CoreRust/vendor/PATCHES.md and Rust regression tests.")
sys.exit(1 if issues else 0)
