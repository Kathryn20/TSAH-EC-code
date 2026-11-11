# Simulation Aim 1

Aim 1 compares four Stage 2 methods at a fixed Stage 1 response count and a
common Stage 2 target. The 1111 manuscript uses `n_S=70`, `x=42`, and
`n_H=300`. The Stage 2 target comes from the Aim 2 rule that passes independent
validation.

| Method | Planning | Recruitment and EC lock |
|---|---|---|
| Support | Working Source PS + Normal prediction with support screening | Checkpoint reassessment/lock and capped CC top-up |
| Matching | Same fitted Source PS and Normal bank; matching replaces screening | Matching at its checkpoint, EC lock and capped CC top-up |
| Planning-only | Shares the Support forecast and initial allocation labels | Completes planned recruitment, then screens/locks EC; no interim reassessment or top-up |
| Randomized-only RCT | No EC planning | M E + M CC; no EC lock |

Within a replicate, methods share historical data and the candidate baseline
sequence. All four methods complete baseline-only recruitment and any applicable
EC lock before the common outcome bank is opened. Outcomes are paired by ID **and arm**; changed assignments
need not yield the same Y. EC usability
reviews use the simulation's DGP harmonization assumption.

## Load

Install the dependencies once with
`install.packages(c("brglm2", "detectseparation", "jsonlite"))`.
Keep the full source checkout together. In RStudio, select its
`user/simulation_aim1.R` file.

```r
entry <- file.choose()
stopifnot(basename(entry) == "simulation_aim1.R")
source(entry)
```

## Prepare the primary comparison

Supply the directory of a completed, passing **formal** Aim 2 validation and an
unused seed. Keep the original validation workflow, source files and R runtime
accessible. The handoff checks the validation records and bounds, resolves the frozen rule,
and looks up `M(42)`. The plan uses `R=2000` packets per overlap and scenario,
with `B=B_boot=1000` and all four methods paired in each packet. Use a fresh output
directory and supply any additional RNG schedules applicable to the new task.

```r
cfg <- aim1_validated_config(
  validation_dir = "~/tsahec_runs/validation01",
  output_dir = "~/tsahec_runs/aim1_primary01",
  master_seed = 2026111111L,
  prior_rng_schedule_files = character() # Add any applicable prior schedule CSVs.
)
plan_dir <- prepare_aim1_user(cfg)
```

Preparation freezes inputs and schedules. The next call starts the simulations.

```r
primary <- run_aim1_user(plan_dir)
```

For an engineering example, use `aim1_config()` with a supplied `M` and small
budgets. That historical interface uses `n_S=68`, has test-only records, and
can be used before a formal Aim 2 validation is available.

## Prespecified sensitivities

Choose one setting from `names(aim1_sensitivity_settings())`. Each sensitivity
uses the same validated target, moderate overlap, both response scenarios by
default, and the manuscript budgets.

| Setting | Change |
|---|---|
| `mild_baseline_shift` | Shift the Stage 2 mean of `X5` to 0.10. Recompute Stage 2 risks and ATE from the fixed outcome coefficients. Compare Support and Planning-only for Table 7. |
| `kappa_030`, `kappa_070` | Use an operational checkpoint fraction of 0.30 or 0.70. |
| `no_truncation` | Use untruncated source-odds weights. |
| `omit_x5` | Omit `X5` from planning, operational and final Source PS fits, including bootstrap refits. |
| `historical_minus_020`, `historical_plus_020` | Add −0.20 or +0.20 to the historical outcome logit. |
| `rho_min_025` | Raise the minimum concurrent-control fraction to 0.25. |

The other sensitivities run Support. Use a separate output directory and an
unused seed for each plan.

For `kappa_030` and `kappa_070`, H0 and H1 within the same replicate share
baseline data, predictive draws, allocation, recruitment, and the EC lock.
Each scenario generates its own outcomes and bootstrap samples.

```r
shift <- aim1_validated_config(
  validation_dir = "~/tsahec_runs/validation01",
  output_dir = "~/tsahec_runs/aim1_shift01",
  master_seed = 2026111112L,
  sensitivity = "mild_baseline_shift",
  prior_rng_schedule_files = file.path(plan_dir, "rng_schedule.csv")
)
shift_dir <- prepare_aim1_user(shift)
# Run when ready: shifted <- run_aim1_user(shift_dir)
```

## Read and export results

`task_status.csv` tracks every requested packet. `method_records.csv` contains
the completed method rows, with recruitment, planning/operational/final ESS,
ATE, bootstrap SE, both CI levels, decision, and fallback status. The run
directory also retains the plan and RNG schedule.

Use both saved files for Tables 3–7 so denominators come from the requested
tasks. Include the mild-shift files with the primary files to populate Table 7.

```r
export_aim1_tables(
  method_records = rbind(primary$method_records, shifted$method_records),
  task_status = rbind(primary$task_status, shifted$task_status),
  output_dir = "~/tsahec_runs/aim1_tables01"
)
```

For the supplementary lock-timing table, include both lock-timing runs in the
same export. `lock_timing.csv` has one row per fraction. It counts each pair
once for operational ESS, discrepancies relative to planning ESS, recruitment
(including top-up and savings), checkpoint and EC lock. A pair contributes
when either scenario has a completed record. The CSV also reports how many
pairs completed both scenarios.

Final ESS is reported separately for H0 and H1, with its mean, SD, and
evaluable count based on available values. Use `sensitivity.csv` for Stage 2
inference and final CC enrollment by scenario. Legacy independent records and
single-scenario runs have no paired summary.

Tables 3–7 retain H0 and H1 separately. The single RCT display row per scenario
in Tables 5–6 uses the moderate-overlap run; the enrollment reference remains
`2*M` in every overlap setting. `status.csv` records which manuscript cells
were requested and completed.

Primary coverage uses valid 95% Wald intervals, including CC-only results.
Availability and Stage 2 rejection use the requested denominator. Bias is
estimated ATE minus the scenario truth, in percentage points. Recruitment
savings use `2*M - (n_E+n_CC)`. ESS forecast error uses the paired operational
minus planning ESS when both are available. The auxiliary 90% interval aligns
with the one-sided 0.05 Stage 2 decision.

See the [core function map](CORE_CODE_MAP.md) for implementation locations.
