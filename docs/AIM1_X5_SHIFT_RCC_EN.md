# Aim 1: Additional Stage 2 X5 shifts

This separate fixed-input study compares Support with Planning-only when the
Stage 2 X5 mean differs from its Stage 1 mean. Historical data and Stage 1
baselines retain their original distributions. The primary and supplementary
deployments and the accepted `tsahec` installation are retained unchanged.
The two new shifts and their repetition count are fixed before these additional
runs; they are separate from the original seven-setting supplementary budget.

## Fixed inputs and budget

| Input | Value |
|---|---|
| Stage 1 fixed input | `n_S=70`, `x=42` |
| Validated Stage 2 target | `M(42)=155` |
| Historical sample | `n_H=300` |
| Overlap | `lambda=.50` |
| Methods | Support and Planning-only |
| Scenarios | H0 and H1 |
| New Stage 2 X5 mean shifts | `0.25`, `0.50` |
| Other design settings | `kappa=.50`, `rho_min=.10`, `xi=.50` |
| Analysis | One-sided `alpha_star=.05`; 95% Wald CI coverage |
| Per-shift/per-scenario repetitions | **2,000 packets, fixed before execution** |
| Inner budgets | `B=B_boot=1000` |
| Proposed master seeds | `2026112591`, `2026112592`, in shift order |

Each new packet executes both methods. Two shifts × two scenarios × 2,000
packets = **8,000 new packets and 16,000 method analyses**. Do not extend the
budget after inspecting results. The new streams must pass preparation checks
against the validation, primary Aim 1 and full supplementary reservations,
including supplementary tasks that have not yet run.

X5 has standard deviation 0.25 under the trial baseline distribution. The four
reported mean shifts are therefore 0, 0.4, 1 and 2 baseline standard deviations.

| Stage 2 X5 mean shift | Standardized shift | Result source |
|---:|---:|---|
| 0 | 0 | Completed moderate-overlap primary Aim 1 records |
| 0.10 | 0.4 | Completed mild-baseline-shift Aim 1 records |
| 0.25 | 1 | New fixed-budget study |
| 0.50 | 2 | New fixed-budget study |

The same conditional outcome model is retained. Under H1, the marginal Stage 2
ATE is recomputed for the shifted baseline distribution; it is not forced to
remain 0.15. Bias, RMSE and coverage use that scenario-specific truth. H0 retains
zero treatment effect. Within each packet, the methods share baselines,
planning draws and initial allocation; outcomes are paired by patient ID and
arm. H0 and H1 have separate packet streams.
Pairing is within a shift and scenario; comparisons across shift levels are
not treated as paired.

## Files and directories

```text
/example/rcc/TSAH-EC-aim1-x5-shift/             deployment
  user/aim1_shift_rcc.R                          source-only user interface
  scripts/server_aim1_shift/aim1_shift_config.R   fixed inputs and seeds
  scripts/server_aim1_shift/run_aim1_shift.R      CLI entry

/example/rcc/tsahec_runs/aim1_x5_shift_run01.launch/ prepare records
/example/rcc/tsahec_runs/aim1_x5_shift_run01/        new study outputs
```

The runtime is read from the original R4000 validation review:

```text
/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK
```

Existing inputs are read from:

```text
/example/rcc/tsahec_runs/aim1_n70_x42_M155_R2000_01
/example/rcc/tsahec_runs/supplementary_run01
```

The supplementary study need not have finished: its complete frozen RNG
reservations must already exist and are checked as inputs. Output files from
the ongoing study are not replaced.

## Check, prepare, submit

After uploading and verifying the deployment, set its location once in the
current shell:

```bash
export TSAHEC_AIM1_SHIFT_PROJECT=/example/rcc/TSAH-EC-aim1-x5-shift
export TSAHEC_AIM1_SHIFT_OUTPUT=/example/rcc/tsahec_runs/aim1_x5_shift_run01
```

Display the fixed configuration and batch plan without reserving streams or
generating data:

```bash
bash "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/submit_aim1_shift.sh" check
```

Submit the preparation job only:

```bash
bash "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/submit_aim1_shift.sh" prepare
```

Preparation requests 1 CPU, 32 GB and 2 hours. It checks the genuine validation
handoff, builds the new fixed plans, reserves streams and writes the frozen
manifests. It does not execute the study packets. Inspect the preparation
receipt, 40-batch schedule, 8,000-packet budget and stream checks before the next
command.

Submit the array and dependent collector only after that review:

```bash
bash "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/submit_aim1_shift.sh" submit
```

The array is `1-40%10`, with 1 CPU, 16 GB and 24 hours per task. The collector
requests 1 CPU, 16 GB and 12 hours, and has an `afterok` dependency on the array.
The wrapper records each accepted Job ID immediately. It requires 41 free
submission slots under the verified `genacc_q` limit of 100; it stops before
submission if other pending/running tasks leave fewer slots. No existing job
is cancelled or changed.

## Forty batches

| Batch IDs | X5 shift | Scenario | Replicates per batch | Method analyses per batch |
|---|---:|---|---:|---:|
| 1–10 | 0.25 | H0 | 200 | 400 |
| 11–20 | 0.25 | H1 | 200 | 400 |
| 21–30 | 0.50 | H0 | 200 | 400 |
| 31–40 | 0.50 | H1 | 200 | 400 |

Replicate ranges are 1–200, 201–400, …, 1801–2000 within each cell. Completed
packets are reused only when their saved identities, checksums and frozen
configuration match. Execution errors are retained and stop the batch; they
are not counted as statistical non-rejections.

## Progress and outputs

```bash
bash "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/submit_aim1_shift.sh" status
```

Inspect `preparation.json`, `frozen.rds`, `batch_schedule.csv`,
`requested_tasks.csv` and `rng_schedule.csv` for the prepared inputs.
`submission/job_ids.tsv` records array/collect IDs. Per-task logs are
`slurm/shift-<arrayID>_<batchID>.out` and `.err`; the latter also records elapsed
time and peak RSS. Batch checkpoints record completed, failed and remaining
packets.

Final outputs include `method_records.csv`, `task_status.csv`, `tables/` and a
checksummed `collection.rds`. Reports combine the two new shifts with the
existing 0 and 0.10 records, preserving their original provenance. Compare
recruitment, planning/operational/final ESS, ATE bias and RMSE, 95% CI coverage,
fixed-input rejection, fallback and paired method differences. These are
fixed-input Aim 1 results, not new Aim 2 calibration or validation results.

| Table file in `tables/` | Contents |
|---|---|
| `x5_shift_comparison.csv` | 16 cells: four shifts × H0/H1 × two methods |
| `x5_shift_forecast.csv` | Forecast discrepancies and ESS availability |
| `x5_shift_paired.csv` | Eight Support-minus-Planning-only paired comparisons |
| `x5_shift_status.csv` | Requested/completed cells and execution completeness |
| `x5_shift_reuse.csv` | Provenance of the existing 0 and 0.10 results |

The new result file has 16,000 method rows. The combined comparison uses
32,000 method rows: 16,000 reused and 16,000 newly executed. Progress distinguishes
packet counts (`completed`, `failed`, `remaining`) from method-analysis counts
(`completed_analyses`, `remaining_analyses`); each successful packet has two
method analyses. A batch is final only when its checkpoint is `completed`.

If a submission fails, keep the saved stdout/stderr, command and any accepted
Job ID. Do not rerun the entire submission command until those records have
been checked. In particular, a collector failure does not mean the array was
rejected.
