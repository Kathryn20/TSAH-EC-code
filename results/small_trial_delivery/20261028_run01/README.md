# Complete finite-trial audit, 2026-10-28

`complete_audit.tar.xz` contains all564 original workflow/verification files,
including the4forced-branch packets,10random trial checkpoints/full packets,
source snapshots, RNG ledger, tests, independent arithmetic checks, planned
interruption, resume evidence and same-sample replay receipts. No draws/records
were discarded for transport. The readable CSV/JSON files beside this README
are copies of selected archive members, not replacements for the full archive.

Read `docs/SMALL_TRIAL_VERIFICATION_20261028_ZH.md` for the scope and interpretation.
Formal calibration/validation execution counts are0; the formal P1 remains open.

Transport verification uses `archive_manifest.json` for the complete archive and
`audit_payload_sha256.json` for every uncompressed member. Download these three
files together, or clone the private repository. Extraction does not run R.

To inspect in a **new empty temporary directory**, run this from the repository
root. An existing destination causes a stop; existing project audits are untouched:

```python
from pathlib import Path
import hashlib, json, tarfile

bundle = Path("results/small_trial_delivery/20261028_run01")
archive = bundle / "complete_audit.tar.xz"
header = json.loads((bundle / "archive_manifest.json").read_text())
payload = json.loads((bundle / "audit_payload_sha256.json").read_text())
assert hashlib.sha256(archive.read_bytes()).hexdigest() == header["sha256"]
destination = Path("/private/tmp/TSAH-EC-small-trial-audit-20261028")
with tarfile.open(archive, "r:xz") as tf:
    expected = {row["path"]: row for row in payload["files"]}
    members = tf.getmembers()
    assert len(members) == len(expected)
    assert {m.name for m in members} == set(expected)
    for m in members:
        name = Path(m.name)
        assert m.isfile() and not name.is_absolute() and ".." not in name.parts
        assert hashlib.sha256(tf.extractfile(m).read()).hexdigest() == expected[m.name]["sha256"]
    destination.mkdir()  # deliberately fails if already present
    for m in members:
        target = destination / m.name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(tf.extractfile(m).read())
print(destination)
```

The data files retain original task paths and source provenance. Moving a saved
plan does not authorize resume under a different root/source/budget. Read the
restored files for review; any future execution needs its explicit matching plan.
