# Supplementary collection recovery

This standalone adapter addresses a CSV import error after the 28,000
supplementary analyses had finished. The original reader returned empty
strings for the 20,000 tasks without a shared conduct ID. The frozen plans
used missing character values. This difference stopped the reporter.

[recover_collect.R](recover_collect.R) checks the study signature and all 120
batch completion records. It reconstructs the assignments from the seven
frozen plans, checks the exact positions of the missing IDs, and decodes the
20,000 empty strings to `NA_character_` in memory. The 8,000 rows with paired
IDs retain their values. All other task fields and row order must agree.

The adapter preserves the original status file and available failure logs.
It delegates reporting to the original collector, verifies the outputs, and
checks the input hashes and RNG state. For a completed collection it checks
the receipt and returns without calling the collector. The [shell wrapper](run.sh)
and [Slurm file](collect_recovery.sbatch) belong in their own deployment,
outside the frozen supplementary project.

The [archival checks](../../docs/supplementary/README.md) exercise the adapter
on fixtures and the decoder on saved task records. The recovery source was
verified against the November 26 deployment bundle. The downloaded review
does not contain the separate RCC job receipts `recovery_before.rds` and
`recovery_completed.rds`. Those receipts would be needed to attribute the
job itself to an exact deployed copy. The original collection receipt covers
the two result CSVs and the seven files in `tables/`.
