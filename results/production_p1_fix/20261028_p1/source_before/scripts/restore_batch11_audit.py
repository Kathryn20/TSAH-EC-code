#!/usr/bin/env python3
"""Verify or restore Batch11 audit volumes without running R or any simulation."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import tarfile
import tempfile


def digest_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("delivery", type=Path)
    parser.add_argument("destination", type=Path, nargs="?")
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    # macOS /var and /tmp are legitimate symlink roots. Canonicalize the user's
    # explicit roots, then reject symlinks introduced inside payload targets.
    args.delivery = args.delivery.resolve()
    if args.destination is not None:
        args.destination = args.destination.resolve()
    if not args.verify_only and args.destination is None:
        parser.error("destination required unless --verify-only")
    transport = json.loads((args.delivery / "batch11_transport.json").read_text())
    manifest_path = args.delivery / "batch11_manifest.json"
    if digest_file(manifest_path) != transport["manifest_sha256"]:
        raise ValueError("Manifest hash differs from transport")
    manifest = json.loads(manifest_path.read_text())
    expected = {row["path"]: row for row in manifest["files"]}
    if len(expected) != len(manifest["files"]):
        raise ValueError("Duplicate manifest paths")
    for name in expected:
        p = PurePosixPath(name)
        if p.is_absolute() or ".." in p.parts:
            raise ValueError("Unsafe payload path")
    with tempfile.TemporaryDirectory(prefix="batch11-verify-") as scratch:
        joined = Path(scratch) / "audit.tar.xz"
        with joined.open("wb") as output:
            for part in transport["parts"]:
                if Path(part["file"]).name != part["file"]:
                    raise ValueError("Unsafe volume name")
                path = args.delivery / part["file"]
                if path.stat().st_size != part["bytes"] or digest_file(path) != part["sha256"]:
                    raise ValueError("Audit volume mismatch: " + part["file"])
                with path.open("rb") as source:
                    for block in iter(lambda: source.read(1024 * 1024), b""):
                        output.write(block)
        if joined.stat().st_size != transport["archive_bytes"] or digest_file(joined) != transport["archive_sha256"]:
            raise ValueError("Whole archive hash mismatch")
        with tarfile.open(joined, "r:xz") as archive:
            members = archive.getmembers()
            names = [m.name for m in members]
            if len(set(names)) != len(names) or set(names) != set(expected) | {"BATCH11_MANIFEST.json"}:
                raise ValueError("Unexpected archive member set")
            if any(not m.isfile() for m in members):
                raise ValueError("Archive must contain regular files only")
            if json.loads(archive.extractfile("BATCH11_MANIFEST.json").read()) != manifest:
                raise ValueError("Internal/external manifests differ")
            # Check every byte and destination before writing any payload file.
            for name, row in expected.items():
                data = archive.extractfile(name).read()
                if len(data) != row["bytes"] or hashlib.sha256(data).hexdigest() != row["sha256"]:
                    raise ValueError("Payload mismatch: " + name)
                if not args.verify_only:
                    target = args.destination / name
                    if any(p.is_symlink() for p in [target, *target.parents]):
                        raise ValueError("Symlink destination")
                    if target.exists() and digest_file(target) != row["sha256"]:
                        raise ValueError("Refusing to overwrite differing file: " + str(target))
            if not args.verify_only:
                for name in expected:
                    target = args.destination / name
                    target.parent.mkdir(parents=True, exist_ok=True)
                    if not target.exists():
                        target.write_bytes(archive.extractfile(name).read())
    print(json.dumps({"verified_payload_files": len(expected), "verified_volumes": len(transport["parts"]),
                      "archive_sha256": transport["archive_sha256"],
                      "mode": "verify_only" if args.verify_only else "restored", "R_or_simulation_executions": 0}))


if __name__ == "__main__":
    main()
