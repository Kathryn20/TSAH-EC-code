# Simulation Aim 2

Open the project root in RStudio. Aim 2 has two steps. **Calibration selects
and freezes one complete M(x) rule. Independent validation evaluates that
rule using fresh trials.**

The local Calibration entry runs a finite `local_debug` workflow from the
maintained source tree. Install its three dependencies once if needed.

```r
install.packages(c("brglm2", "detectseparation", "jsonlite"))
```

## 1. Calibration

**Inputs and operation**

This small example uses one fixed M grid. Each candidate is a complete mapping
for all continuation counts. The reference-screen thresholds are `.10/.80`;
complete-trial MC acceptance uses `U0<=.05` and `L1>=.80`.

```r
source("user/aim2_calibration.R")

calibration_input <- list(
  n_S = 70L, r_L = 20L, r_U = 50L,
  p0 = .45, p1 = .60,
  experimental_prior = c(1, 1),
  control_prior = c(4.5, 5.5),
  M_range = 155:162,
  eta_grid = .91,
  theta_U_grid = .50,
  max_shortlist = 3L,
  n_H = 300L, lambda = .50, kappa = .50,
  R_calibration = 5L, B = 20L, B_boot = 30L,
  null_max = .05, alternative_min = .80,
  seed = 2026111017L,  # Replace with your prespecified seed.
  output_dir = "~/tsahec_runs/calibration_debug01",
  rng_registry_dir = "~/tsahec_runs/prior_rng"  # Existing directory, or NULL.
)

plan_dir <- prepare_aim2_calibration(calibration_input)
result <- run_aim2_calibration(plan_dir)

result$calibration_summary
result$selected_mapping
result$status
```

`aim2_calibration_config()` constructs the same input format with defaults.
Preparation fills omitted defaults, validates every field and saves complete
candidate maps and the reference shortlist. It generates no patient data.
Execution creates shared baseline reservoirs and matched component streams,
runs H0/H1 complete trials, and assesses every shortlisted map. Each trial
jointly generates Stage 1 baselines and outcomes, applies the gate, queries its
realized x, and runs the full hybrid Stage 2 procedure when M(x)>0.

| Parameter group | Meaning and supported defaults |
|---|---|
| Stage 1 | `n_S=70`, futility at `x<=20`, early positive at `x>=50` |
| Reference scenarios | H0 E/C `.45/.45`; H1 `.60/.45`; realized x is generated per trial |
| Planning | E `Beta(1,1)`, C `Beta(4.5,5.5)`, `theta_L=.10` |
| Search | User-supplied fixed `M_range`, `eta_grid`, `theta_U_grid`; at most three unique shortlisted mappings |
| Reference screening | `reference_null_max=.10`, `reference_alternative_min=.80` |
| Downstream design | Working six-main-effect Source PS, Normal prediction, support screening; `rho_min=.10`, `xi=.50`, `alpha_star=.05`, CC cap `M` |
| DGP | Stable six-covariate baselines, user-supplied `n_H` and `lambda`; optional six finite `beta_X` coefficients |
| Budget | `R_calibration` per rule per scenario; local debug supports R<=20, B<=50, B_boot<=100 |
| Run | New output directory, prespecified seed and optional existing prior RNG registry |

Preparation also checks the registered project schedules and any schedule files
supplied through the registry. Its saved source, runtime, inputs and prior
schedule fingerprints bind the task. For the same task, `resume=TRUE` checks
and skips completed trial checkpoints.

```r
result <- run_aim2_calibration(plan_dir, resume = TRUE)
# Read an existing result without executing trials.
saved <- read_aim2_calibration(plan_dir)
```

**Outputs**

| Result field | Saved file or meaning |
|---|---|
| `input` | Actual parameters in `configuration.csv` |
| `candidate_mappings` | All unique complete maps, M=0 paths and selected PreP in `candidate_mappings.csv` |
| `reference_summary` | Reference probabilities/enrollment in `reference_summary.csv`; aliases in `candidate_aliases.csv` |
| `calibration_summary` | H0/H1 counts, early/ATE contributions, pi+, MCSE, CP bounds, enrollment and unresolved counts in `calibration_summary.csv` |
| `candidate_assessments`, `ranking` | MC conditions, H1 enrollment and prespecified ranking in corresponding CSVs |
| `selected_candidate_id`, `selected_mapping` | Local debug selection, or NULL |
| `status` | `no_candidate_advanced`, `no_admissible_design`, `completed_with_winner` or `incomplete_execution` |
| `frozen_design` | NULL for local debug; formal qualification and validation handoff remain pending |

The whole result is saved in `calibration_output.rds`. `calibration_status.json`
records its qualification and execution counts. The `workflow/` folder preserves
raw task records, RNG schedules, checkpoints, representative complete-trial
audits and timings. Software errors preserve partial results and stop.

Every result has `test_only=TRUE`, `mode="local_debug"`,
`calibration_status="not_calibrated"` and `validation_status="not_performed"`.
A tiny debug budget can complete successfully while selecting no admissible
candidate. Formal R2000/B1000/B_boot1000 execution requires its separately
qualified profile and is rejected by this entry.

The exact reference-only floor scan remains available through
[`run_aim2_reference()`](../../user/aim2_reference.R). Its historical configuration
and results retain their recorded versions.

## 2. Independent validation

**Inputs**

Use the selected rule's calibration evidence and matching frozen design,
`R=5000` per H0/H1 scenario, a separate prespecified seed, prior RNG schedules,
and a new output directory. `B=B_boot=1000` and all design/analysis settings
are inherited from the evaluated frozen implementation.

**Operation**

The core API is loaded with `source("R/load_validation.R")`. It provides
`make_independent_validation_plan()` and `run_independent_validation()` to check
the winner, prepare a sealed plan and run fresh H0/H1 complete trials.
The simplified local user configuration and run entry are pending. Preparation
requires matching formal calibration evidence. The current profile awaits
a qualified calibration winner.

**Outputs**

Read `trial_records.csv`, `classification.json`, `validation_status.json`
and the scenario summaries. The joint result is `passing`, `failing`,
`inconclusive` or `incomplete_execution`. Passing requires `U0<=.05` and
`L1>=.80` using the conservative Clopper–Pearson bounds.

Use `export_table8()` to report the two positive contributions, pi+ and MCSE,
enrollment, RCT enrollment savings, unresolved proportion and joint validation
classification. After passing validation, a positive M(42) supplies the primary
fixed input for Aim 1.
