# Batch8 source and numerical precision pilot

See `docs/SOURCE_PRECISION_PILOT_BATCH8_ZH.md` for code, definitions, fixed budgets and descriptive findings. Oracle population density ratios are used for unscreened-source and planning diagnostics only; all downstream/final analyses use the original working method.

The pilot completed two baseline packets, 12 working fixed-input Stage 2 paths, and 12 frozen-data bootstrap numeric jobs. It does not select a winner, certify precision, change production B/B_boot, or run formal calibration/validation.

The base64 parts plus `transport_manifest.json` carry the exact saved banks, repeated resample indices, patients, source/runtime provenance, tests, independent audit and exact source snapshots. Restore without running any trial or bank:

```sh
python3 scripts/restore_batch8_audit.py /path/to/NEW_DESTINATION
```

Archive and member SHA256 are checked before restoration; existing different files are never overwritten. Exact tested sources are under `results/batch8_delivery/tested_source/`. Direct GitHub text checks normalize terminal whitespace; this archive preserves original bytes and historical source identities.
