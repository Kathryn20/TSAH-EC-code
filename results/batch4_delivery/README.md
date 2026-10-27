# Batch 4 finite pilot delivery

40 workflow trials + 30 paired runtime executions; no calibration or independent validation.

The numbered base64 parts and transport_manifest.json preserve the exact local audit ZIP, all70 checkpoints, two full representative audits, verification evidence and tested-source bytes.

Restore into a NEW directory (no trials run):

```sh
python3 scripts/restore_batch4_audit.py /private/tmp/tsah_batch4_restored
```

The script verifies SHA256 and refuses differing existing files. Tested-source snapshots are separate from active R files. GitHub Code-view terminal-newline normalization does not alter these archived bytes.

Readable compact results are also published under this delivery directory. Full local outputs: results/batch4_pilots/20261026_batch4/.
