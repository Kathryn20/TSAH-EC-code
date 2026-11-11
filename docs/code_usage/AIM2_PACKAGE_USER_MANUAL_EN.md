# Simulation Aim 2

Aim 2 has two steps: **Calibration selects and freezes one complete M(x)
rule. Independent validation evaluates that rule using fresh trials.**
Open the project root in R and keep the source folders together. Install the
three dependencies once if needed:

```r
install.packages(c("brglm2", "detectseparation", "jsonlite"))
```

## 1. Calibration

**Inputs and operation**

The example uses the current manuscript search and a small workflow budget.
Each candidate is a complete mapping for every continuation count, including
M=0 paths. Preparation computes mappings and reference screening without
generating patients. The explicit run call executes complete hybrid trials.

```r
source("user/aim2_calibration.R")

calibration_input <- aim2_calibration_config(
  n_S = 70L, r_L = 20L, r_U = 50L,
  p0 = .45, p1 = .60,
  experimental_prior = c(1, 1),
  control_prior = c(4.5, 5.5),
  M_range = 101:200,
  eta_grid = (90:99) / 100,
  theta_U_grid = c(.50, .60, .70, .80),
  n_H = 300L, lambda = .50, kappa = .50,
  R_calibration = 5L, B = 50L, B_boot = 100L,
  seed = 2026111101L,  # Replace with your prespecified unused seed.
  output_dir = "~/tsahec_runs/calibration_debug01",
  rng_registry_dir = NULL  # Or an existing directory of applicable schedules.
)

plan_dir <- prepare_aim2_calibration(calibration_input, mode = "local_debug")
calibration <- run_aim2_calibration(plan_dir)
calibration$calibration_summary
calibration$selected_mapping
calibration$status
```

The constructor supplies the remaining defaults below. A raw named list with
the same fields is also accepted. Unknown fields are rejected.

| Parameter group | Meaning and current settings |
|---|---|
| Stage 1 | `n_S=70`; futility at `x<=20`, early positive at `x>=50`; continuation at `x=21:49` |
| Reference scenarios | H0 E/C `.45/.45`; H1 `.60/.45`; x is generated in each complete trial |
| Planning priors | E `Beta(1,1)`; C `Beta(4.5,5.5)`, mean .45 and concentration 10; edit `experimental_prior` or `control_prior` for a separate debug specification |
| Planning thresholds | `eta_grid` defines posterior success; `theta_U_grid` is the required predictive probability; `theta_L=.10` labels zero-target paths |
| Search | `M_range=101:200`, eta `.90:.99`, theta_U `.50/.60/.70/.80`: 40 pairs; complete-vector deduplication, then at most three shortlisted mappings |
| Reference screening | `reference_null_max=.10`, `reference_alternative_min=.80` |
| Hybrid MC acceptance | `null_max=.05`, `alternative_min=.80`; require `U0<=.05` and `L1>=.80` |
| Downstream rules | Working six-main-effect Source PS, Normal prediction, support screening; `rho_min=.10`, `xi=.50`, `alpha_star=.05`, CC cap `M` |
| DGP | Stable trial baselines; historical pool `n_H=300`, mixture `lambda=.50`; six fixed `beta_X` coefficients |
| Numerical budget | R per mapping per scenario; B prediction draws per trial; B_boot bootstrap resamples per analysis |
| Run | New output directory, prespecified seed and applicable prior RNG schedules |

M fixes the Stage 2 E enrollment target and control-information target. EC
planning and recruitment determine actual CC enrollment. The manuscript source
is Overleaf commit `3d0b1ae7003dbf4a1f31d1f49696b991903c23bb`.

`local_debug` supports R<=20, B<=50 and B_boot<=100. Its outputs remain
`test_only=TRUE`, `calibration_status="not_calibrated"` and
`validation_status="not_performed"`. A small workflow result cannot supply a
qualified validation rule.

For formal calibration, retain the complete manuscript profile and explicitly
set its budget and mode. The following run call starts formal execution when
invoked; preparation alone generates no patients:

```r
formal_input <- calibration_input
formal_input$R_calibration <- 2000L
formal_input$B <- 1000L
formal_input$B_boot <- 1000L
formal_input$seed <- 2026111102L  # Replace with a separate prespecified unused seed.
formal_input$output_dir <- "~/tsahec_runs/calibration_formal01"

formal_dir <- prepare_aim2_calibration(formal_input, mode = "formal_calibration")
calibration <- run_aim2_calibration(formal_dir)
```

Each complete trial jointly generates Stage 1 X/Y, applies the gate and looks up
M at its realized x. For M>0 it executes EC planning, recruitment, reassessment,
EC lock, CC top-up and the final Stage 2 ATE test. Overall pi+ combines the early
benchmark-positive and Stage 2 comparative-positive paths, each counted once.
MC bounds use all requested trials, conservatively retaining unresolved decisions.
Qualifying mappings are ranked by H1 mean new enrollment, then higher pi1+,
smaller maximum M, smaller mean M including zeros, and ascending eta/theta_U.

**Outputs**

| Result field | Saved file or meaning |
|---|---|
| `input` | Actual parameters in `configuration.csv` |
| `candidate_mappings` | Complete maps, M=0 paths and selected PreP in `candidate_mappings.csv` |
| `reference_summary` | Reference probabilities/enrollment in `reference_summary.csv`; pair aliases in `candidate_aliases.csv` |
| `calibration_summary` | H0/H1 counts, early/ATE contributions, pi+, MCSE, CP bounds, enrollment and unresolved counts |
| `candidate_assessments`, `ranking` | MC conditions and prespecified ranking |
| `selected_candidate_id`, `selected_mapping` | Selected mapping, or NULL |
| `status` | `no_candidate_advanced`, `no_admissible_design`, `completed_with_winner` or `incomplete_execution` |
| `calibration_evidence`, `frozen_design` | Formal evidence and qualified frozen rule; debug outputs and absent winners do not provide a frozen design |

Read the complete result with `read_aim2_calibration(plan_dir)`. The saved
`calibration_output.rds` and `calibration_status.json` record qualification and
execution counts. In formal mode, `workflow/calibration_evidence.rds` preserves
the recomputable evidence; `frozen_design.rds` is written only for a winner.
The workflow retains requested records, streams, checkpoints, timings and audits.
For an existing task, `resume=TRUE` requires the original configuration, runtime
and source version and skips completed checkpoints. Software errors save partial
results and stop.

## 2. Independent validation

**Inputs and operation**

Use the matching evidence and frozen rule from completed formal calibration,
either as R objects or RDS paths. Validation inherits the complete M(x), reference
scenarios, downstream rules, B and B_boot. Supply R_validation, an independent
seed, a new output directory and applicable prior RNG schedules.

```r
source("user/aim2_validation.R")

validation_input <- aim2_validation_config(
  frozen_design = calibration$frozen_design,
  calibration_evidence = calibration$calibration_evidence,
  R_validation = 5000L,
  seed = 2026111103L,  # Replace with a separate prespecified unused seed.
  output_dir = "~/tsahec_runs/validation01",
  rng_registry_dir = NULL  # Or an existing directory of applicable schedules.
)

validation_dir <- prepare_aim2_validation(validation_input)
validation <- run_aim2_validation(validation_dir)
validation$validation_summary
validation$classification
```

Preparation recomputes qualification and checks R=5000 with inherited
B=B_boot=1000. It saves a plan without allocating streams or generating patients.
Without a qualified winner, it saves `readiness.json`, an empty summary and
`validation_output.rds`, then stops before RNG/data generation. A debug result
cannot replace the required rule. Read a stopped result with
`read_aim2_validation(output_dir)`.

**Outputs**

| Result field | Meaning |
|---|---|
| `input`, `readiness` | Actual inputs and qualification result |
| `validation_summary` | H0/H1 requested/completed counts, early/ATE contributions, pi+, MCSE, CP bounds, new enrollment and unresolved counts |
| `classification` | `passing`, `failing`, `inconclusive`, `incomplete_execution`, or `not_performed` |
| `formal_validation_trials`, `debug_trials` | Separate execution counts |
| `frozen_design`, `frozen_design_id` | Exact rule and analysis implementation evaluated |

Read `validation_output.rds`, `validation_summary.csv` and
`validation_status.json`. Requested records, independent streams, checkpoints,
timings and audits remain in the workflow directory. Validation evaluates the
frozen rule without searching or selecting again. An original interrupted task
can resume; changes to rules, budget, sources or seed require a new task.

Use `export_table8()` with the original formal validation classification to report
Table 8. After passing validation, a positive M(42) supplies the primary fixed
input for Aim 1. Engineering fixture checks are isolated under
[`development/debug/`](../../development/debug/); they retain test-only labels
and do not substitute for formal calibration or independent validation.
