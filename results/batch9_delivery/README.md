# Batch 9 prediction planning pilot

See docs/PREDICTION_PILOT_BATCH9_ZH.md and docs/PREDICTION_OPTIONS_BATCH9_ZH.md.

36 unique banks / 9000 predictive cohorts / 108 nested prefixes. No new patients, outcomes, Stage 2, final bootstrap, calibration or validation executions. No method/design winner. 1404 local and 827 independent checks passed.

The binary archive plus archive_manifest.json preserve exact banks, indices/weights/RNG states, tests, source snapshots, the initial two-bank controller interruption and explicit recovery provenance. The imported two banks were not generated again.

Restore the binary archive without running a bank or trial:

```sh
python3 scripts/restore_batch9_audit.py /absolute/path/to/NEW_DESTINATION
```

A base64/transport_manifest alternative is also retained locally. Archive/member SHA256 checks precede extraction. Existing different files are never overwritten. Artifacts retain original source identities/paths.

GitHub synchronization is pending: connector returned 404, local Git has no usable authentication, and browser upload failed after the user re-enabled file-URL access. No remote commit is claimed.
