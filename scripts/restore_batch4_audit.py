"""Restore the exact Batch 4 audit archive from verified base64; no trials run.

Usage: python3 scripts/restore_batch4_audit.py [NEW_DESTINATION]
Existing identical files are allowed; differing files are never overwritten.
"""
import base64
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import sys
import zipfile


def restore(destination=None):
    repo = Path(__file__).resolve().parents[1]
    delivery = repo / "results/batch4_delivery"
    spec = json.loads((delivery / "transport_manifest.json").read_text())
    payload = base64.b64decode("".join((delivery / part).read_text()
                                     for part in spec["base64_files"]))
    if hashlib.sha256(payload).hexdigest() != spec["archive_sha256"]:
        raise ValueError("Archive checksum mismatch; nothing extracted")
    destination = Path(destination).resolve() if destination else repo
    with zipfile.ZipFile(io.BytesIO(payload)) as archive:
        files = archive.infolist()
        names = [item.filename for item in files]
        if len(names) != len(set(names)) or set(names) != set(spec["files"]):
            raise ValueError("Archive member manifest mismatch")
        for item in files:
            name = PurePosixPath(item.filename)
            if name.is_absolute() or ".." in name.parts or item.is_dir():
                raise ValueError("Invalid archive member")
            target = (destination / item.filename).resolve()
            if not target.is_relative_to(destination):
                raise ValueError("Archive member escapes destination")
            data = archive.read(item)
            if hashlib.sha256(data).hexdigest() != spec["files"][item.filename]:
                raise ValueError("Member checksum mismatch")
            if target.exists() and (not target.is_file() or target.read_bytes() != data):
                raise FileExistsError(f"Refusing differing existing file: {target}")
        for item in files:
            target = destination / item.filename
            target.parent.mkdir(parents=True, exist_ok=True)
            if not target.exists():
                target.write_bytes(archive.read(item))
    print(f"Verified {len(files)} exact files; restored to {destination}. No trials executed.")


if __name__ == "__main__":
    restore(sys.argv[1] if len(sys.argv) > 1 else None)
