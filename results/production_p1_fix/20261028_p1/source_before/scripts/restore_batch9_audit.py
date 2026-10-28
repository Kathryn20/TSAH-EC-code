"""Restore exact Batch 9 artifacts from verified text transport; no trials run.

Usage: python3 scripts/restore_batch8_audit.py [NEW_DESTINATION]
Existing identical files are allowed; differing files are never overwritten.
"""
import base64
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import sys
import tarfile


def restore(destination=None):
    repo = Path(__file__).resolve().parents[1]
    delivery = repo / "results/batch9_delivery"
    manifest_file = delivery / "archive_manifest.json"
    if manifest_file.exists() and (delivery / "batch9_audits.tar.xz").exists():
        manifest = json.loads(manifest_file.read_text())
        payload = (delivery / "batch9_audits.tar.xz").read_bytes()
    else:
        manifest = json.loads((delivery / "transport_manifest.json").read_text())
        payload = base64.b64decode("".join((delivery / name).read_text()
                                         for name in manifest["base64_files"]))
    if hashlib.sha256(payload).hexdigest() != manifest["archive_sha256"]:
        raise ValueError("Archive checksum mismatch; nothing restored")
    destination = Path(destination).resolve() if destination else repo
    with tarfile.open(fileobj=io.BytesIO(payload), mode="r:xz") as archive:
        members = archive.getmembers()
        names = [member.name for member in members]
        if len(names) != len(set(names)) or set(names) != set(manifest["files"]):
            raise ValueError("Archive member manifest mismatch")
        for member in members:
            name = PurePosixPath(member.name)
            if not member.isfile() or name.is_absolute() or ".." in name.parts:
                raise ValueError("Invalid archive member")
            target = (destination / member.name).resolve()
            if not target.is_relative_to(destination):
                raise ValueError("Archive member escapes destination")
            data = archive.extractfile(member).read()
            if hashlib.sha256(data).hexdigest() != manifest["files"][member.name]:
                raise ValueError("Member checksum mismatch")
            if target.exists() and (not target.is_file() or target.read_bytes() != data):
                raise FileExistsError(f"Refusing differing file: {target}")
        for member in members:
            target = destination / member.name
            target.parent.mkdir(parents=True, exist_ok=True)
            if not target.exists():
                target.write_bytes(archive.extractfile(member).read())
    print(f"Verified {len(members)} exact files; restored to {destination}. No trials run.")


if __name__ == "__main__":
    restore(sys.argv[1] if len(sys.argv) > 1 else None)
