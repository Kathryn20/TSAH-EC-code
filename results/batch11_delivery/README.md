# Batch 11 conditional numerical precision pilot

Main method: working Source PS + original Normal joint prediction.
Manuscript/main-design/production defaults remain unchanged. No winner is selected.

The frozen plan requests 40 planning banks (Bmax=2000), 4 new fixed-input Stage 2
analysis datasets, and 40 bootstrap numeric jobs (Bbootmax=2000). Two old baseline
packets and four old M140/B100 analysis datasets are reused without re-labelling.
All prefixes use the predeclared 250/500/1000/2000 grid. Complete two-stage trials,
formal calibration and formal independent validation executions are zero.

The delivery preserves full raw prediction and bootstrap draws, repeated resample
indices, fit/retry evidence, screening/weights/ESS/CC, frozen data/review, all task
states/streams, precision checks, tests, runtime, resume evidence and original inputs.

- `batch11_manifest.json`: SHA-256 and byte count of every audit payload file.
- `batch11_transport.json`: whole-archive SHA-256 and ordered volume hashes.
- `batch11_audits.tar.xz.partNN`: consecutive byte volumes, each at most45MiB;
  all volumes are needed. Splitting does not discard or resample any evidence.

From the repository root, verify without running R:

```sh
python3 scripts/restore_batch11_audit.py results/batch11_delivery --verify-only
```

Add a new destination directory instead of `--verify-only` to restore all payloads.
Existing differing files are never overwritten. Frozen RDS source identities and
original absolute paths are preserved rather than re-stamped for another machine.

See `docs/NUMERICAL_PRECISION_PILOT_BATCH11_ZH.md` for actual findings and limits.
Remote synchronization receipts are recorded separately after publication.
