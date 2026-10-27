# Batch7 delivery

Production-capable calibration producer, recomputing adapter, frozen-winner handoff and explicit independent-validation dispatcher are implemented. The actual small-budget search has no winner. Formal calibration and validation executions are both zero.

See `docs/CALIBRATION_VALIDATION_HANDOFF_BATCH7_ZH.md` for code, contracts, checks and remaining scientific work. The actual workflow used 30 calibration-handoff debug trials and 10 independent trials of an unselected manuscript fixture; its classification is inconclusive, not validated.

`batch7_audits.part*.base64` plus `transport_manifest.json` carry the exact local binary/text audit, tests, source snapshots and the prior candidate-source snapshot. SHA256 verifies both the archive and every member. Restore without running any trial:

```sh
python3 scripts/restore_batch7_audit.py /path/to/NEW_DESTINATION
```

Default restoration uses the checkout and refuses any existing different file. Exact tested sources are under `results/batch7_delivery/tested_source/`; historical artifacts are never relabelled. Direct GitHub source-file checks use the visible text view; the archive preserves exact bytes.
