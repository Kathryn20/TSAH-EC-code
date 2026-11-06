#!/usr/bin/env python3
"""Verify/restore the immutable Batch 10 audit bundle; never execute R/pilots."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import tarfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("destination", type=Path, nargs="?")
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text())
    expected = {r["path"]: r for r in manifest["files"]}
    if len(expected) != len(manifest["files"]):
        raise ValueError("Duplicate manifest paths")
    for name in expected:
        p = PurePosixPath(name)
        if p.is_absolute() or ".." in p.parts:
            raise ValueError("Unsafe manifest path")
    if not args.verify_only and args.destination is None:
        parser.error("destination is required unless --verify-only")
    with tarfile.open(args.archive, "r:xz") as archive:
        members = archive.getmembers()
        names = [m.name for m in members]
        if len(set(names)) != len(names) or set(names) != set(expected) | {"BATCH10_MANIFEST.json"}:
            raise ValueError("Archive member set differs from manifest")
        if any(not m.isfile() for m in members):
            raise ValueError("Only regular files are allowed")
        internal = json.loads(archive.extractfile("BATCH10_MANIFEST.json").read())
        if internal != manifest:
            raise ValueError("Internal/external manifests differ")
        # Verify all bytes and existing destinations before writing anything.
        for name, row in expected.items():
            content = archive.extractfile(name).read()
            if len(content) != row["bytes"] or hashlib.sha256(content).hexdigest() != row["sha256"]:
                raise ValueError("Hash/size mismatch: " + name)
            if not args.verify_only:
                target = args.destination / name
                parent = target.parent
                while parent != args.destination.parent:
                    if parent.is_symlink():
                        raise ValueError("Symlink destination: " + str(parent))
                    if parent == args.destination:
                        break
                    parent = parent.parent
                if target.is_symlink() or (target.exists() and
                        hashlib.sha256(target.read_bytes()).hexdigest() != row["sha256"]):
                    raise ValueError("Refusing to overwrite differing file: " + str(target))
        if not args.verify_only:
            for name in expected:
                target = args.destination / name
                target.parent.mkdir(parents=True, exist_ok=True)
                if not target.exists():
                    target.write_bytes(archive.extractfile(name).read())
    print(json.dumps({"verified_payload_files": len(expected), "mode": "verify_only" if args.verify_only else "restored",
                      "R_or_pilot_executions": 0}, ensure_ascii=False))


if __name__ == "__main__":
    main()
