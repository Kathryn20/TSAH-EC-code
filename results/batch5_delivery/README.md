# Batch 5 hybrid workflow debug delivery

6 threshold pairs / 6 unique mappings / 3 shortlisted mappings / 120 candidate-level trial executions. No formal calibration or independent validation. Selection is null under the R20 MC criterion.

Numbered base64 parts and transport_manifest.json preserve exact local files: the sealed whole search, all120 checkpoints,6 original fixed-ID audit packets,1 labeled same-sample Stage2 replay, math/artifact/resume verification, and source snapshots.

Restore into a NEW directory, without running trials:

```sh
python3 scripts/restore_batch5_audit.py /private/tmp/tsah_batch5_restored
```

SHA256 is checked before writing; differing existing files are never overwritten. Tested-source snapshots are stored separately from active R files. GitHub Code-view terminal-newline normalization does not change archived bytes.

Readable reference_screen.csv, hybrid_assessment.csv, selection.json and verification_summary.json accompany the binary transport. Full local result directory: results/batch5_debug/20261026_batch5/.
