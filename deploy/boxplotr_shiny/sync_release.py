#!/usr/bin/env python3
"""Synchronize a reviewed Git archive; refuse drift and roll back failed probes.

Does not install runtimes, replace the shared MCP gateway, or rewrite analytics.
The baseline is private deployment evidence, never part of the build context.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import tempfile
import time
import urllib.error
import urllib.request


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None


def replace_file(source, target, owner, mode):
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".sync-", delete=False) as out:
        temporary = Path(out.name)
        try:
            out.write(source.read_bytes())
            out.flush()
            os.fsync(out.fileno())
            os.fchmod(out.fileno(), mode)
            os.fchown(out.fileno(), *owner)
            os.replace(temporary, target)
        finally:
            temporary.unlink(missing_ok=True)


def synchronize(source, app, analytics, baseline, backup, probe):
    expected_analytics = digest(source / "deploy/analytics/chemgrid-analytics.js")
    if expected_analytics != baseline["@analytics"] or digest(analytics) != expected_analytics:
        raise RuntimeError("Analytics changed: reconcile the newest production script first")
    paths = [name for name in baseline if not name.startswith("@")]
    for name in paths:
        relative = Path(name)
        if relative.is_absolute() or ".." in relative.parts:
            raise ValueError("Invalid application path")
        if not (app / name).resolve().is_relative_to(app.resolve()):
            raise ValueError("Application path escapes deployment directory")
        if not (source / name).is_file():
            raise RuntimeError(f"Release is missing {name}")
        if digest(app / name) != baseline[name]:
            raise RuntimeError(f"Production changed since baseline: {name}")
    changed = [name for name in paths if digest(source / name) != baseline[name]]
    backup.mkdir(parents=True, mode=0o700, exist_ok=False)
    metadata = {}
    for name in changed:
        target = app / name
        original = target.stat() if target.exists() else app.stat()
        metadata[name] = {"existed": target.exists(), "owner": [original.st_uid, original.st_gid],
                          "mode": stat.S_IMODE(original.st_mode) if target.exists() else 0o644}
        if target.exists():
            saved = backup / name
            saved.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(target, saved)
    (backup / "before.json").write_text(json.dumps(metadata, indent=2) + "\n")
    applied = []
    try:
        for name in changed:
            entry = metadata[name]
            replace_file(source / name, app / name, entry["owner"], entry["mode"])
            applied.append(name)
        if changed:
            (app / "restart.txt").touch()
        probe()
        for name in paths:
            if digest(app / name) != digest(source / name):
                raise RuntimeError(f"Post-deployment hash mismatch: {name}")
        if digest(analytics) != expected_analytics:
            raise RuntimeError("Analytics changed during deployment")
    except Exception:
        for name in reversed(applied):
            entry = metadata[name]
            if entry["existed"]:
                replace_file(backup / name, app / name, entry["owner"], entry["mode"])
            else:
                (app / name).unlink()
        if applied:
            (app / "restart.txt").touch()
        raise
    return {"changed": changed, "sha256": {name: digest(app / name) for name in paths},
            "analytics_sha256": expected_analytics, "backup": str(backup)}


def public_probe():
    for attempt in range(8):
        try:
            request = urllib.request.Request("https://boxplotr.chemgrid.org/", headers={
                "User-Agent": "TyersChem-deployment-validation/sync"})
            with urllib.request.urlopen(request, timeout=30) as response:
                page = response.read()
            if b'name="description"' not in page or b"Free Online Box Plot" not in page:
                raise RuntimeError("Updated BoxPlotR UI was not served")
            return
        except (OSError, RuntimeError) as error:
            if attempt == 7:
                raise RuntimeError("Public application probe failed; application files rolled back") from error
            time.sleep(5)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--backup", type=Path, required=True)
    parser.add_argument("--commit", required=True)
    args = parser.parse_args()
    if os.geteuid() != 0 or not re.fullmatch(r"[0-9a-f]{40}", args.commit):
        parser.error("Run as root with a full reviewed commit SHA")
    result = synchronize(args.source, Path("/srv/shiny-server/boxplotr"),
                         Path("/var/www/html/chemgrid-analytics.js"),
                         json.loads(args.baseline.read_text()), args.backup, public_probe)
    result["commit"] = args.commit
    (args.source.parent / "deployment.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
