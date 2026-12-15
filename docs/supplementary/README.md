# Supplementary analyses for the December 7 manuscript

The completed study `supplementary_run01` evaluated seven changes to the
support-screening design. Each setting used 2,000 replicates under H0 and
2,000 under H1, giving **28,000 scenario analyses in 120 batches**.
The fixed inputs were n_S = 70, x = 42, M = 155, n_H = 300 and historical
overlap λ = 0.50. Each analysis used 1,000 planning draws and a bootstrap
budget of 1,000. The study used the frozen rule from independent validation.

## Settings and inputs

| Sensitivity key | Change from the primary setting | Seed | Batches |
|---|---|---:|---|
| `kappa_030` | Checkpoint 2 at κ = 0.30 | 2026112491 | 1–10 |
| `kappa_070` | Checkpoint 2 at κ = 0.70 | 2026112492 | 11–20 |
| `rho_min_025` | Minimum CC fraction 0.25, final EC mixing cap 0.75 | 2026112493 | 21–40 |
| `no_truncation` | Remove weight truncation at all three assessments | 2026112494 | 41–60 |
| `omit_x5` | Omit X5 from each source PS fit, retaining X5 in the data model | 2026112495 | 61–80 |
| `historical_minus_020` | Decrease historical control log odds of response by 0.20 | 2026112496 | 81–100 |
| `historical_plus_020` | Increase historical control log odds of response by 0.20 | 2026112497 | 101–120 |

Within each κ setting, H0 and H1 share the recruitment and EC lock decisions for
the same replicate. Each of the first 20 batches contains 200 such pairs.
The remaining 100 batches each contain 200 single-scenario analyses. The two
κ settings together contribute 4,000 pairs. Each setting has its own seed.

[configuration.json](configuration.json) is the saved run configuration with
the RCC home directory replaced by `/example/rcc`. [version.json](version.json)
identifies the study, collection receipt, software versions and input hashes.
The computation used `tsahec 0.1.0` from [b5ae76e](https://github.com/Kathryn20/TSAH-EC-code/tree/b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51).
The [planning files](planning/) predate execution. Their status fields describe
the preparation stage. See the [task](planning/SUPPLEMENTARY_RCC_TASKS.csv)
and [batch](planning/SUPPLEMENTARY_RCC_BATCHES.csv) manifests for the planned
settings and the [controller](../../R/simulation/supplementary_rcc.R) for the
actual dispatch and collection logic.

## Which records contribute to each export?

The identifiers S1–S5 below are the original RCC export names. Manuscript table
numbering can change independently of those names.

| Export | Rows | Record source |
|---|---:|---|
| `tableS1_settings.csv` | 8 | Seven new settings plus the existing mild X5 shift, which adds zero runs |
| `tableS2_sensitivity.csv` | 14 | Seven new settings, each reported under H0 and H1 |
| `tableS3_fallback_limits.csv` | 20 | 18 fixed-input groups from primary Aim 1 and two Stage 2 groups from independent validation |
| `tableS4_bootstrap_se.csv` | 20 | Stable-baseline primary records, with the randomized-only comparison reported once per scenario |
| `tableS5_lock_timing.csv` | 2 | The same paired κ records as S2, with recruitment and lock metrics counted once per pair |

The S1 value `completed_Table7` refers to the historical primary export for
the 0.4 SD X5 shift. The independent validation results in the December 7
manuscript have a separate source. The S3 validation denominators are 714
entrants under H0 and 3,641 under H1. For these rows the number of CC-only
analyses and the number reaching the CC cap were both zero. The field
`numerical_fallback_n` is unavailable in the validation records and stays blank.

The [Aim 1 reporter](../../R/reporting/aim1_tables.R) supplies S2 and S5.
[Supplementary diagnostics](../../R/reporting/supplementary_tables.R) compute
S3 and S4 from saved records. The [recovery adapter](../../exports/TSAH-EC-supplementary-collect-recovery/README.md)
handles missing conduct IDs during collection.

## Verify the saved results

Run from the repository root. For the first command, Python 3.9+ is sufficient.
The second command also requires the original supplementary review directory.
The R check uses the b5ae76e installation of `tsahec` and `jsonlite`. Use only
trusted RDS files. Keep the three private input directories outside the repository.

```sh
python3 docs/supplementary/check_archive.py
supp="/path/to/supplementary_run01"
primary="/path/to/primary-results"
validation="/path/to/validation_R4000_review.kOzeDK"
python3 docs/supplementary/check_archive.py --review "$supp"
Rscript --vanilla docs/supplementary/check_results.R "$supp" "$primary" "$validation"
```

- The supplementary directory contains `configuration.json`, `preparation.json`,
  `frozen.rds`, `collection.rds`, `method_records.csv`, `task_status.csv`, and a
  `tables/` subdirectory with the five exports, `new_run_status.csv` and
  `existing_result_status.csv`.
- The primary directory supplies `method_records.csv` and `task_status.csv`.
- The validation review supplies `workflow/trial_records.csv`.

The Python check verifies [sources.csv](sources.csv) and, with `--review`,
the 13 files hashed at archival time. It reconstructs the original home prefix
in memory to check the archived file digests. The R check compares the 14
runtime fingerprints with the frozen study, checks tasks, pair IDs and batch
assignments, and recalculates the five tables and two status files. It requires
identical missing-value positions and compares numeric cells within
`1e-10 * max(1, abs(recalculated))`. Both audit scripts were added after the run.

For isolated controller, reporting, recovery and command-line tests, use
`python3 docs/supplementary/check_archive.py --tests`. This requires the same
R installation, Bash and `sha256sum`. The tests use temporary copies and a
mock scheduler. The archived scientific pair test generates samples when run
separately and is excluded from these checks.

## Deployment history

[Server scripts](../../scripts/server_supplementary/README.md) use the original
validation launcher environment and a separate deployment checksum manifest.
The 20 [test stream reservations](../../provenance/local_test_rng_schedule.csv)
prevent reuse of streams from earlier local checks.

To inspect the original source layout privately, append
`--export-sources /path/to/new-private-directory` to the Python command with
`--review`. It writes separate supplementary and recovery directories with
the original source bytes and new source-only SHA256 manifests. The export
contains private paths. Keep it outside Git. This command does not launch jobs.

A complete server replay additionally needs the accepted installation,
original deployment and input manifests, validation and primary run directories,
RNG history, seven frozen plans, progress receipts and packet files. The checks
above read the existing exports without generating patients or bootstrap samples.
