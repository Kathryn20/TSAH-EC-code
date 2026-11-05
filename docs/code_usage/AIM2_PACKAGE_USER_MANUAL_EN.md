# tsahec User Manual · Simulation Aim 2

This manual applies to `tsahec 0.1.0` and manuscript commit `386214537f8dac33967dbc7576053ab533f0e262`. Updated on November 5, 2026. A formal winning rule has yet to be selected.

The Aim 2 workflow is PreP-based `M(x)` construction → reference screening → full hybrid-trial calibration → rule selection and freezing → independent validation → Table 8. Use `local_preview` for a small workflow run. In `formal` mode, the runner automatically proceeds to independent validation after selecting a winner.

## 1. Prepare the files

| File | Source |
|---|---|
| `tsahec_0.1.0.tar.gz` | R package archive supplied by the maintainer |
| `run_simulation_aim2.R` | [Download the pinned version](https://github.com/Kathryn20/TSAH-EC-code/blob/cd7c62eca4931efc0b1b5eb371898f471ade7c0a/scripts/package/run_simulation_aim2.R) using the raw-file download option on GitHub |

Download and save both files. The package can be installed directly from the `.tar.gz` archive.

## 2. Install and load

In the RStudio Console, install the dependencies and the local package. When the file dialog opens, select `tsahec_0.1.0.tar.gz`.

```r
install.packages(c("brglm2", "detectseparation", "jsonlite"))
install.packages(file.choose(), repos = NULL, type = "source")
library(tsahec)
```

Load the Aim 2 runner by selecting `run_simulation_aim2.R`.

```r
source(file.choose())
```

In subsequent R sessions, run `library(tsahec)` and load the runner again.

## 3. Configure and run a preview

After loading the runner, enter the example below. It constructs one candidate `M(x)` mapping and requests 5 complete trials under each of H0 and H1, with `B=B_boot=1000`.

```r
work <- path.expand("~/tsahec_server_smoke")
dir.create(file.path(work, "runs"), recursive = TRUE, showWarnings = FALSE)
aim2 <- list(
  stage1 = list(n_S = 68L, r_L = 28L, r_U = 45L),
  reference = list(p0 = 0.45, p1 = 0.60),
  search = list(
    M_range = 140:200,
    eta_grid = 0.93,
    theta_U_grid = 0.45
  ),
  budget = list(
    R_calibration = 5L,
    R_validation = 0L,
    B = 1000L,
    B_boot = 1000L
  ),
  run = list(
    output_dir = tempfile("aim2_preview_", tmpdir = file.path(work, "runs")),
    calibration_seed = 2026110511L
  ),
  report = list(x_for_aim1 = 41L)
)

plan_dir <- prepare_aim2(aim2, mode = "local_preview")
print(read.csv(file.path(plan_dir, "plan_summary.csv")))
print(read.csv(file.path(plan_dir, "reference_shortlist.csv")))
cat("Output directory ", plan_dir, "\n")
```

`prepare_aim2()` computes PreP, deduplicates mappings, performs reference screening, and saves the plan. After checking the task count, execute the following line to generate trial data and run the applicable Stage 2 analyses.

```r
preview <- run_aim2(plan_dir)
```

| Parameter | Meaning or restriction |
|---|---|
| `n_S`, `r_L`, `r_U` | Stage 1 sample size and boundaries. `x<=r_L` gives futility, `x>=r_U` gives an early positive decision, and intermediate values give continuation |
| `p0`, `p1` | Experimental-arm marginal response rates under H0/H1. The reference control response rate is `p0` |
| `M_range` | Prespecified range of Stage 2 experimental-arm sizes. For each `x`, the planner finds the smallest size satisfying the PreP requirement within this range |
| `eta_grid`, `theta_U_grid` | Candidate thresholds for posterior superiority and PreP |
| `R_calibration` | Complete trials per candidate mapping per scenario. Preview mode accepts integers from 1 to 200 |
| `R_validation` | Fixed at 0 in preview mode |
| `B`, `B_boot` | Planning-prediction and final-bootstrap budgets for each applicable trial |
| `x_for_aim1` | Position at which to report the mapping. Each simulated trial generates its own `x` |
| `output_dir`, `calibration_seed` | New task directory and prespecified, registered master seed |

The primary method uses working Source PS with Normal prediction. Fixed planning parameters are experimental `Beta(1,1)`, control `Beta(9,11)`, `theta_L=.10`, `alpha_star=.05`, `kappa=.50`, `rho_min=.10`, and `xi=.50`. `M` is both the Stage 2 experimental-arm enrollment target and the control-information target. EC information and recruitment rules determine actual concurrent-control (CC) enrollment.

With a larger threshold grid, identical mappings are deduplicated and at most 3 mappings advance. The maximum task count is `3 × 2 × R_calibration`. The seed is illustrative and should be checked against actual prior RNG records before use. Preview mode accepts `B>=1` and `B_boot>=2`. Formal budgets are specified in Section 6.

## 4. Read preview results

```r
summary_file <- file.path(plan_dir, "preview_candidate_summary.csv")
if (file.exists(summary_file)) print(read.csv(summary_file))

plan <- readRDS(file.path(plan_dir, "aim2_plan.rds"))
ids <- plan$preparation$shortlist_ids
if (length(ids)) {
  id <- ids[[1L]]
  print(plan$preparation$candidates[[id]]$target_rule$mapping)
  batch <- tsahec::read_trial_batch(file.path(plan_dir, "preview", id))
  print(batch$records[, c("task_id", "scenario_id", "status", "x", "M",
                         "path", "stage1_positive", "stage2_positive",
                         "phi_pos", "n_new")])
}
```

Each trial uses its generated `x` to query the same complete mapping. A Stage 1 stopping decision or continuation with `M=0` ends that trial. Other trials proceed to Stage 2 with the corresponding `M(x)`.

| Summary column | Meaning |
|---|---|
| `M_at_report_x` | Candidate target size at `x_for_aim1` |
| `R`, `stage2_started` | Requested trials and trials that entered Stage 2 |
| `early_positive`, `ate_positive` | Counts of Stage 1 early positive decisions and positive Stage 2 ATE tests |
| `pi_plus` | `(early_positive + ate_positive) / R` when every decision is known |
| `mc_lower`, `mc_upper` | 95% Clopper–Pearson endpoints with conservative treatment of unknown decisions |
| `unresolved` | Number of unknown decisions |
| `mean_new_enrollment` | Mean new enrollment across Stage 1 and actual Stage 2 E/CC cohorts |
| `validation_status`, `test_only` | `not_performed` and `TRUE` in preview mode |

`pi0+` and `pi1+` are the probabilities of any positive program decision under H0/H1, including a Stage 1 early positive decision. The denominator is all requested trials. Formal MC admissibility requires `H0 mc_upper<=.05`, `H1 mc_lower>=.80`, and completion of the prespecified search. Interpret small-sample point estimates together with their MC bounds and execution status.

Candidates share applicable component streams. Their summaries may coincide when the generated `x` values lead to the same `M`.

## 5. Resume a run

Load the same package version and runner, then replace the path below with the previously printed `plan_dir`.

```r
plan_dir <- "/absolute/path/to/the/existing/aim2_run"
stopifnot(file.exists(file.path(plan_dir, "aim2_plan.rds")))
result <- run_aim2(plan_dir, resume = TRUE)
```

Resume skips completed trials and verifies the original directory, configuration, R environment, and source code. Formal mode also verifies the RNG registry. Create a new plan when changing parameters, budgets, seeds, the package, or the execution environment, and retain the original audit.

## 6. Configure and execute a formal run

Before launch, verify the execution environment, capacity, and resources, and prepare the actual prior RNG registry. Resource requirements are documented in the [Batch 12 preflight](../BATCH12_PREFLIGHT.md). Place applicable prior tasks' `rng_schedule.csv` files under `prior_rng/`, preserving their relative directories. Each CSV must contain a valid `rng_state` column.

The formal entry point requires 60 threshold pairs, calibration `R=2000` per candidate per scenario, validation `R=5000` per scenario, and `B=B_boot=1000`. Load the code in Section 2 and prepare the plan below. Both seeds are examples to be checked and registered before use.

```r
work <- path.expand("~/tsahec_server_smoke")
dir.create(file.path(work, "runs"), recursive = TRUE, showWarnings = FALSE)
registry <- file.path(work, "prior_rng")
schedules <- list.files(registry, pattern = "^rng_schedule\\.csv$",
                        recursive = TRUE, full.names = TRUE)
if (!length(schedules)) stop("Prepare the actual prior RNG registry first.")

formal <- list(
  stage1 = list(n_S = 68L, r_L = 28L, r_U = 45L),
  reference = list(p0 = 0.45, p1 = 0.60),
  search = list(
    M_range = 140:200,
    eta_grid = (90:99) / 100,
    theta_U_grid = seq.int(35L, 60L, by = 5L) / 100
  ),
  budget = list(
    R_calibration = 2000L,
    R_validation = 5000L,
    B = 1000L,
    B_boot = 1000L
  ),
  run = list(
    output_dir = tempfile("aim2_formal_", tmpdir = file.path(work, "runs")),
    rng_registry_dir = registry,
    calibration_seed = 2026110521L,
    validation_seed = 2026110522L
  ),
  report = list(x_for_aim1 = 41L)
)

formal_plan_dir <- prepare_aim2(formal, mode = "formal")
print(read.csv(file.path(formal_plan_dir, "plan_summary.csv")))
```

After checking prerequisites and the plan, launch the run. This call automatically proceeds to independent validation and Table 8 export after selecting a winner.

```r
formal_result <- run_aim2(formal_plan_dir)
```

Admissible candidates are ranked by the lowest H1 mean new enrollment, then the highest H1 positive-decision probability, the smallest maximum `M(x)`, and the smallest mean `M(x)`. Eta and theta_U provide the final deterministic ordering. If no candidate is admissible, the runner returns `no_admissible_design` with an empty selection. Incomplete execution produces incomplete evidence.

Up to 3 mappings request 12,000 calibration trials in total. A selected winner leads to 10,000 validation trials. The current runner executes serially, with one process writing each batch checkpoint.

## 7. Formal outputs and the Aim 1 handoff

| Path | Contents |
|---|---|
| `aim2_plan.rds`, `plan_summary.csv` | Complete plan and requested budgets |
| `reference_shortlist.csv` | Candidates from reference screening |
| `calibration/` | Calibration tasks, RNG streams, evidence, and selection results |
| `frozen_design.rds`, `selected_M_map.csv` | Frozen rule and complete mapping when a winner exists, including `M=0` |
| `validation/` | Independent records and `classification.json` |
| `table8/table8.csv` | Table 8 summary and joint classification |
| `table8/table8_rct_pairs.csv` | Trial-level RCT reference enrollment comparisons |
| `aim2_status.csv` | Final status, candidate ID, and `M_for_aim1` |

Read the files produced by the completed stages.

```r
status_file <- file.path(formal_plan_dir, "aim2_status.csv")
if (file.exists(status_file)) print(read.csv(status_file))
classification_file <- file.path(formal_plan_dir, "validation", "classification.json")
if (file.exists(classification_file)) {
  classification <- jsonlite::read_json(classification_file, simplifyVector = TRUE)
  print(classification[c("classification", "counts", "CP_bounds")])
}
table8_file <- file.path(formal_plan_dir, "table8", "table8.csv")
if (file.exists(table8_file)) print(read.csv(table8_file))
```

Validation is classified as `passing`, `failing`, `inconclusive`, or `incomplete_execution`. `M_for_aim1` is populated only when validation is `passing` and `M>0` at the reporting position. Aim 1 methods use the same `M_psi_star(41)`, with CC recruitment and EC use determined by each method's rules.

For Table 8, RCT reference enrollment is `n_S` on stopping paths and `n_S+2M` after Stage 2 entry. Subtract actual `n_S+n_E+n_CC` for each trial, then average within scenario to obtain `mean_reduction_vs_rct`. Incomplete enrollment remains missing. `positive_lower/upper` describe the probability range arising from unknown decisions. CP confidence endpoints are stored in the classification's `CP_bounds`.

## 8. Troubleshooting

| Error or symptom | Action |
|---|---|
| File not found | Run `file.choose()` again and select the intended file |
| Missing dependency | Install the dependency and retain the first ERROR with surrounding log lines |
| `unused argument (mode=...)` | Pass `mode` to `prepare_aim2()` and check the runner version |
| Formal mode rejects the grid or budget | Use the frozen values in Section 6. Use a new preview plan for exploratory changes |
| Integrity or resume checks fail | Verify the original path, configuration, package, R environment, and source code. Retain the original checkpoint |
| Preview produces no trial output | Check `plan_summary.csv`. No candidate may have passed reference screening |

For troubleshooting, retain the executed line, first complete error, `R.version.string`, `.libPaths()`, and output directory. Find source files in the [function index](../code_review/CURRENT_FUNCTION_INDEX_ZH.md) and RNG/audit details in the [execution guide](CURRENT_RUN_MECHANISM_ZH.md).
