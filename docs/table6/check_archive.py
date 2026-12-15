#!/usr/bin/env python3
"""Check the source inventory and optional original exports. No R or Slurm calls."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
from shutil import copy2

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as src:
        for block in iter(lambda: src.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def verify(path, expected):
    if not path.is_file() or digest(path) != expected:
        raise ValueError(f"Missing or changed file: {path}")


def verify_export(label, folder):
    entries = (HERE / f"{label}_export.sha256").read_text().splitlines()
    for line in entries:
        sha, rel = line.split("  ", 1)
        verify(folder / rel, sha)
    raw = (folder / "configuration.json").read_text()
    cfg = json.loads(raw)
    home = str(Path(cfg["output_dir"]).parents[1])
    redacted = json.loads(raw.replace(home, "/example/rcc"))
    if redacted != json.loads((HERE / f"{label}_configuration.json").read_text()):
        raise ValueError(f"Published settings differ from {label} configuration")
    print(f"PASS: {label}, {len(entries)} archived files and published settings")


def stage(sources, target):
    # Separate snapshots are required by the original server scripts.
    # The new manifests describe the public copies, never the historical RCC deployment.
    target.mkdir(parents=True, exist_ok=False)
    for study in ("primary", "additional"):
        folder = target / study
        lines = []
        for entry in sources:
            if entry["study"] != study or entry["role"] not in ("frozen_source", "reservation"):
                continue
            rel = entry["path"]
            destination = folder / rel
            destination.parent.mkdir(parents=True, exist_ok=True)
            copy2(ROOT / rel, destination)
            verify(destination, entry["repository_sha256"])
            lines.append(f"{entry['repository_sha256']}  {rel}\n")
        (folder / "SHA256SUMS").write_text("".join(lines))
        print(f"Staged {len(lines)} files under {folder}")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--primary", type=Path, help="Original Aim 1 export directory")
    cli.add_argument("--additional", type=Path, help="Additional X5 export directory")
    cli.add_argument("--stage", type=Path, help="Optional new directory for two source snapshots")
    args = cli.parse_args()
    with (HERE / "sources.csv").open(newline="") as stream:
        sources = list(csv.DictReader(stream))
    for entry in sources:
        verify(ROOT / entry["path"], entry["repository_sha256"])
    for study, expected in (("primary", 7), ("additional", 14)):
        frozen = [e for e in sources if e["study"] == study and e["role"] == "frozen_source"]
        if len({e["path"] for e in frozen}) != expected or not all(e["frozen_md5"] for e in frozen):
            raise ValueError(f"Incomplete {study} inventory")
    print(f"PASS: {len(sources)} source, configuration and reference entries")
    for study, directory in (("primary", args.primary), ("additional", args.additional)):
        if directory is not None:
            verify_export(study, directory)
    if args.stage is not None:
        stage(sources, args.stage)


if __name__ == "__main__":
    main()
