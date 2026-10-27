# Batch 10 immutable audit delivery

Planning-only true-X benchmark; nS=68, nH=230, lambda=.5, supplied x=41, M=140.
6 new physical X banks (1500 reference cohorts/210000 baseline rows), 12 score/planning banks,
36 inherited Batch 9 banks, 144 combined B-prefix summaries. No winner was selected.
Actual enrollment/outcomes/Stage2/final bootstrap/two-stage trials/formal calibration/validation: all zero.

- `batch10_audits.tar.xz`: all new raw X/scores/masks/IDs/weights, summaries, test and resume evidence,
  independently recomputed audit, required inherited input banks/registries, and evaluated source files.
- `batch10_manifest.json`: per-payload-file SHA-256 and byte count. The identical manifest is inside the archive.
- `scripts/restore_batch10_audit.py`: verify all archive bytes or restore without executing R.

From the repository root:

```sh
python3 scripts/restore_batch10_audit.py results/batch10_delivery/batch10_audits.tar.xz results/batch10_delivery/batch10_manifest.json --verify-only
```

Supply a new destination directory instead of `--verify-only` to restore. Differing files will not be overwritten.
Original absolute paths and source identities in frozen RDS artifacts are intentionally preserved;
restoring on another machine does not re-stamp historical provenance or authorize rerunning the pilot.

See `docs/TRUE_X_PILOT_BATCH10_ZH.md`. Clinical design and manuscript remain unchanged.
Remote sync/hash receipts are recorded separately after publication; no post-sync Monte Carlo execution is needed.
