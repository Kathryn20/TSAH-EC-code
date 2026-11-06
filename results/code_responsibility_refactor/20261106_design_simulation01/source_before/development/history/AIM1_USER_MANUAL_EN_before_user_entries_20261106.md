# tsahec User Manual · Simulation Aim 1

Aim 1 evaluates Stage 2 planning, recruitment and ATE inference at a fixed Stage 1 input and target size. Its workflow is:

**fixed x and M → shared baselines and prediction bank → four recruitment/EC-lock paths → shared ID-and-arm outcomes → final analyses → method records and audit.**

The current interfaces are repository-source functions. They are not exports in the existing installed `tsahec` 0.1.0 package. The four-method implementation and its first debug audit were synchronized in commit [`adba9ed`](https://github.com/Kathryn20/TSAH-EC-code/commit/adba9edbda47d962ddfdfd8d32b0ec896660d1a5).

## 1. Prepare and load

Use a complete repository checkout containing `R/load_aim1.R` and its dependencies. Open that repository as the RStudio working directory. If necessary, change `project` below to the checkout's location on your computer.

```r
project <- path.expand("~/Desktop/TSAH-EC-code")
setwd(project)
stopifnot(file.exists("R/load_aim1.R"))

# Install dependencies once if they are not already available.
# install.packages(c("brglm2", "detectseparation", "jsonlite"))

# Include the existing private library if that is where you installed them.
lib <- path.expand("~/Library/R/tsahec-library")
if (dir.exists(lib)) .libPaths(c(lib, .libPaths()))

source("R/load_aim1.R")
```

Loading defines the functions without generating data. Replacing an installed package is not required for this repository interface.

## 2. Enter the fixed-input configuration

This example declares one H1 task at moderate overlap. The seed is an example for a new task; the supplied registry is checked for reused component states.

```r
parent <- path.expand("~/tsahec_runs/aim1_preview")
dir.create(parent, recursive = TRUE, showWarnings = FALSE)

prior <- unlist(lapply(c("results", path.expand("~/tsahec_runs")), function(root) {
  list.files(root, pattern = "^(rng_schedule|rng_streams)\\.csv$",
             recursive = TRUE, full.names = TRUE)
}), use.names = FALSE)
prior <- unique(normalizePath(as.character(prior), mustWork = TRUE))
# Append applicable schedules from other computers or locations before preparing.

aim1 <- list(
  plan_name = "aim1_local_preview",
  n_S = 68L, x = 41L, M = 140L, n_H = 230L,
  scenario_ids = "H1",
  settings = list(
    moderate = list(lambda = .50, baseline_profile = "stable")
  ),
  methods = c("support", "matching", "planning_only", "rct_only"),
  R = 1L, B = 100L, B_boot = 100L,
  master_seed = 2026110591L,
  manuscript_commit = "f7494c47be9e8f1caee6365d8affeedfb35d93d6",
  output_dir = tempfile("aim1_", tmpdir = parent),
  M_source = "supplied_debug",
  kappa = .50, rho_min = .10, xi = .50,
  alpha_star = .05, p0 = .45, p1 = .60,
  prior_rng_schedule_files = prior
)

plan <- prepare_aim1_plan(aim1)
print(plan$tasks)
```

`prepare_aim1_plan()` checks the inputs and freezes task identities, truth, source/runtime fingerprints and component RNG states. It neither creates the task directory nor generates patients, predictive cohorts or bootstrap resamples. Create a new plan on the execution computer rather than changing the fingerprints of a plan created elsewhere.

| Input | Meaning and current support |
|---|---|
| `n_S`, `x` | Stage 1 sample size and supplied response count. Currently `n_S=68` and continuation `x=29:44` are supported; the illustration uses `x=41` |
| `M` | Positive fixed Stage 2 E enrollment target and control-information target. RCT enrolls M in each arm; EC methods determine actual CC enrollment |
| `n_H` | Number of historical candidates; the primary setting is 230 |
| `scenario_ids` | `"H0"`, `"H1"`, or `c("H0", "H1")`. Trial-population ATE is 0 under H0 and .15 under H1 in the stable primary model |
| `lambda` | Well-aligned mixture fraction in the historical population. It is not the fraction selected as EC or retained as ESS. Primary overlap values are .80, .50 and .20 |
| `baseline_profile` | Currently only `"stable"` is implemented |
| `methods` | All four methods must be declared using the names shown above |
| `R` | Number of tasks per setting per scenario declared in the plan. Preparing the plan does not execute them |
| `B` | Number of future-score cohort draws for EC planning. One bank is shared by the three EC methods within a task |
| `B_boot` | Requested bootstrap resamples for each method's final analysis branch; whole-analysis CC-only fallback is retained |
| `kappa=.50` | Support and Matching reassess at the first allocation where both arm-specific recruitment thresholds are reached |
| `rho_min=.10` | Minimum CC fraction and minimum CC mixing share; the CC recruitment cap remains M |
| `xi=.50` | Quantile of draw-level ESS used as Planning ESS; .50 gives the median |
| `alpha_star=.05` | Frozen one-sided Stage 2 test level. Reported Wald intervals have level `1-2*alpha_star=.90` |
| `p0=.45`, `p1=.60` | Reference trial-population response probabilities used to calibrate the outcome-generating model |
| `M_source` | Currently only `"supplied_debug"` is accepted; it does not certify the target as selected or validated |
| `master_seed`, `prior_rng_schedule_files` | Prespecified root seed and applicable prior schedule CSVs. Checks cover only the schedules supplied |
| `manuscript_commit`, `output_dir` | Source reference and a new output root |

The current primary interface requires the stated values of kappa, rho_min, xi, alpha_star, p0 and p1. Unsupported changes are rejected. Eta, theta_U and Beta priors are not inputs to this fixed-M workflow: Aim 1 does not search or recalibrate M. Formal primary results require the positive target `M_psi_star(41)` from a selected rule that passed independent validation; that qualified handoff is not yet implemented here.

Stage 1 baselines are generated unconditionally, with x supplied separately. No Stage 1 Y, gate or target-map query is run. These fixed-input results therefore do not estimate q0/q1 conditional on a realized Stage 1 response count, or the complete-design pi0+/pi1+.

## 3. Execute a small task

For the one-task configuration above:

```r
dir.create(plan$spec$output_dir, recursive = TRUE, showWarnings = FALSE)
saveRDS(plan, file.path(plan$spec$output_dir, "aim1_plan.rds"))

result <- run_aim1_replicate(
  plan, setting_id = "moderate", scenario_id = "H1", replicate_id = 1L
)

result$method_records[, c(
  "method", "planning_ess", "n_cc_plan", "n_cc_final", "n_locked_ec",
  "ess_op", "ess_lock", "final_ec_ess", "ate", "se",
  "ci_lower", "ci_upper", "phi2", "analysis_status"
)]
cat("Audit directory:", result$audit_path, "\n")
```

One call executes one task and returns four method rows. It does not execute all R tasks automatically. An existing task directory is refused. A data/software error saves `failure.rds` and execution status and then stops; it is not converted to a statistical non-rejection.

For a small two-scenario preview, change `scenario_ids=c("H0","H1")` and, for example, `R=10L` **before** preparing a new plan. Use a new registered master seed and refresh the prior schedules to include the earlier task. A new output directory alone does not make reused streams independent. Instead of the single-task call above, use this simple serial loop to execute its declared tasks and save combined raw records:

```r
rows <- vector("list", nrow(plan$tasks))
for (i in seq_len(nrow(plan$tasks))) {
  task <- plan$tasks[i, ]
  one <- run_aim1_replicate(plan, task$setting_id,
                          task$scenario_id, task$replicate_id)
  rows[[i]] <- one$method_records
  rm(one)
}
records <- do.call(rbind, rows)
write.csv(records, file.path(plan$spec$output_dir, "method_records_all.csv"),
          row.names = FALSE)
```

This loop is a small-preview example, not a batch controller with automatic restart, parallel scheduling or formal table export. It stops on an error. Do not restart it over completed task directories. Do not change the source, runtime, registry or frozen settings during the task.

## 4. Understand the four methods and shared components

| Method | Planning and recruitment |
|---|---|
| `support` | Support screening in planning and at the first simultaneous checkpoint; reassessment, EC lock and capped CC top-up |
| `matching` | Same fitted Source PS and predictive scores, with 1:1 nearest-neighbor screening with replacement and unique historical IDs; its own CC quota, checkpoint and top-up |
| `planning_only` | Same Support forecast and initial allocation; completes the initial quota, then screens and locks ECs using the full randomized cohort; no intermediate reassessment or top-up |
| `rct_only` | M E and M CC; no EC and CC-only final analysis |

All methods share one baseline packet and the same candidate-ID order. All conduct/lock decisions are baseline-only and finish before outcomes are opened. Outcomes use one common uniform per patient ID and arm, with separate E and CC uniforms; the same ID and arm across methods have identical probabilities, uniforms and Y. Historical outcomes are shared by ID. Method-specific bootstrap streams are independent, so different cohorts are not described as having identical bootstrap indices.

## 5. Read the outputs

| Path inside each task directory | Contents |
|---|---|
| `plan.rds`, `rng_schedule.csv` | Frozen configuration, task identity, source and component streams |
| `shared_packet.rds` | Baselines, original fitted planning provider, predictive bank and shared outcome bank |
| `*_baselines.csv`, `*_planning_draws.csv` | Baseline-only inputs and per-draw planning results |
| `method_records.csv` | Four rows, 102 columns: recruitment, ESS, estimation, inference, applicability and provenance |
| `method_status.csv`, `run_status.json` | Execution completion and counts |
| `methods/<method>/result.rds` | Complete method implementation and analysis, including bootstrap indices |
| `methods/<method>/*.csv` | Completed patients, outcome pairing, locked IDs, weights and bootstrap draws |
| `methods/<method>/audit_events.json` | Fit/retry, recruitment, review, lock and analysis events |
| `replicate.rds`, `artifact_manifest.csv` | Complete returned result and original file-integrity manifest |

Planning-only operational ESS is NA; its end-of-recruitment lock ESS is saved separately as `ess_lock`. RCT EC ESS is NA and its locked count is zero. Numerical unavailability is not an observed empty-pool ESS of zero. Stage 2 enrollment is `N2=n_e_final+n_cc_final`; savings are `2*M-N2`, excluding the Stage 1 baseline count. Final CC-only fallback remains part of each EC method's analysis.

The retained [first debug audit](../../results/aim1_interface_debug/20261105_x41_M140_H1/REPORT.md) contains the completed four-method example and independent checks. Reading its CSV/RDS files does not run simulation.

## 6. From raw records to Tables 3–7

| Manuscript table | Required records and summaries |
|---|---|
| Table 3 | Planning ESS, initial CC and initial E allocation; mean/SD and applicable counts |
| Table 4 | Operational/final ESS; paired `ess_op-planning_ess`, MAE, RMSE and shortfall frequency |
| Table 5 | CC top-up, final CC, N2, recruitment savings, checkpoint counts, overshoot and remaining CC |
| Table 6 | Stage 2 rejection and MCSE, ATE bias/RMSE, coverage and CI availability by scenario, overlap and method |
| Table 7 | Support versus planning-only under the prespecified Stage 2 baseline shift; stable rows reuse the moderate-overlap records |

Rejection summaries retain all requested replicates; unresolved decisions require bounds. Estimation/recruitment summaries disclose evaluable counts. Coverage uses valid intervals, including CC-only analyses, and availability is reported separately. These are fixed-input Stage 2 quantities, not complete-design positive-decision probabilities.

Current records support inspection of the stable setting. The formal Tables 3–7 aggregation/export layer, qualified M handoff, shift profile and outer batch/restart controller remain to be implemented. A large R does not enable these missing features.

## 7. Local runtime and formal scale

The saved moderate-overlap H1 debug task took 4.9 seconds for all four methods at B=B_boot=100 on the development Mac. This is one observation, not a Mac mini or formal-budget benchmark. Increasing both internal budgets to 1000 needs a small timing/space pilot on the intended computer; Firth retries, fallback, overlap and I/O affect the cost.

Local execution is suitable for small previews and engineering checks. The manuscript's stable comparison expands to 3 overlaps × 2 scenarios × R=5000 = 30,000 shared packets, or 120,000 method analyses with the current four-method task. Table 7 adds shifted Support/planning-only analyses; its stable rows are reused. Aim 1 avoids candidate search, but every fixed-input task enters Stage 2.

Tables 3–7 reuse the same underlying records rather than requiring five independent simulation runs. Choose the final execution machine after measuring full-budget time and retained audit size and completing the missing batch interfaces. This manual does not launch a run or change formal R, B or B_boot.
