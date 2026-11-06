# Purpose: finite same-sample regression after the directory-only migration.
# Input: NEW output directory; two original saved historical inputs and streams.
# Output: exact scientific-object comparisons and fresh replay packets.
# Executes two same-sample kernels, not new independent trials or calibration.
source("R/load_trial_runtime.R")
source("R/load_fixed_input_prototype.R")
require_prototype_dependencies()
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L) stop("Supply one NEW regression output directory.")
out <- .complete_audit_directory(args[[1L]], must_be_new = TRUE)
if (!dir.create(out, recursive = TRUE)) stop("Cannot create new regression directory.")
started <- proc.time()[["elapsed"]]
paths <- c(complete = "results/complete_trial_debug/seed_20261026/replicate.rds",
           fixed_input = "results/fixed_input_prototype/seed_20261026/replicate.rds")
before <- tools::md5sum(paths)
plan_fields <- c("planning_ess", "ec_credit", "n_cc_plan", "status", "reason",
                 "draws", "draw_ids", "reference_size", "score_radius")
analysis_fields <- c("estimate", "se", "ci_lower", "ci_upper", "p_one_sided", "z", "phi2",
  "ci_available", "analysis_status", "analysis_branch", "ess_final", "ess_final_status",
  "omega_ec", "omega_cc", "means", "weights", "balance", "bootstrap", "bootstrap_indices", "locked_ids")
science <- function(value) {
  stopifnot(all(c("streams", "data", "plan", "implementation", "outcomes", "analysis") %in% names(value)),
    all(plan_fields %in% names(value$plan)), all(analysis_fields %in% names(value$analysis)))
  list(streams = value$streams, data = value$data, plan = value$plan[plan_fields],
    trial = value$implementation$trial, lock = value$implementation$locked_ec,
    eligibility = value$implementation$ec_eligible,
    operation = value$implementation$operation[c("n_e", "n_cc", "ess", "ec_credit", "n_cc_req", "n_cc_final")],
    allocation = value$implementation$allocation, outcomes = value$outcomes,
    analysis = value$analysis[analysis_fields])
}
tryCatch({
  historical <- readRDS(paths[["complete"]])
  complete <- replay_complete_trial(historical, file.path(out, "failures"))
  checks <- c(complete_science = identical(science(historical), science(complete)),
    complete_gate = identical(historical$gate, complete$gate),
    complete_map_query = identical(historical$target, complete$target),
    complete_record = identical(historical$record, complete$record),
    complete_original_rule = identical(historical$target_rule, complete$target_rule),
    complete_original_design = identical(historical$design_spec, complete$design_spec),
    complete_original_run = identical(historical$run_spec, complete$run_spec))
  old <- readRDS(paths[["fixed_input"]])
  stopifnot(old$config$n_S == 49L, old$config$x == 30L, old$config$M == 52L,
            identical(make_prototype_streams(old$config$seed), old$streams))
  fixed <- run_fixed_input_replicate(old$config, failure_dir = file.path(out, "failures"))
  checks <- c(checks, fixed_input_science = identical(science(old), science(fixed)),
    fixed_input_config = identical(old$config, fixed$config),
    original_input_files_unchanged = identical(before, tools::md5sum(paths)))
  saveRDS(complete, file.path(out, "complete_replayed.rds"), version = 3L)
  saveRDS(fixed, file.path(out, "fixed_input_replayed.rds"), version = 3L)
  report <- list(status = if (all(checks)) "passed" else "failed", checks = as.list(checks),
    comparison = "exact identical() scientific objects; timing/audit wall clocks excluded",
    same_sample_kernel_executions = 2L, new_independent_trials = 0L,
    formal_calibration = 0L, formal_validation = 0L,
    original_complete = list(x = historical$record$x, M = historical$record$M,
      B = historical$run_spec$B, B_boot = historical$run_spec$B_boot,
      replay_source = complete$replay$source),
    original_fixed_input = list(n_S = old$config$n_S, x = old$config$x, M = old$config$M,
      B = old$config$B, B_boot = old$config$B_boot, manuscript_commit = old$config$manuscript_commit),
    current_execution_sources = trial_batch_source_fingerprints(tsah_source_files("all")),
    elapsed_sec = proc.time()[["elapsed"]] - started)
  jsonlite::write_json(report, file.path(out, "regression.json"), pretty = TRUE,
    auto_unbox = TRUE, null = "null", na = "null", digits = 16)
  writeLines(capture.output(sessionInfo()), file.path(out, "session_info.txt"))
  if (!all(checks)) stop("Layout regression changed scientific objects; see regression.json.")
  cat("Layout same-sample regressions passed:", length(checks), "exact checks; 2 replays, 0 new independent trials.\n")
}, error = function(e) {
  saveRDS(list(error = conditionMessage(e), class = class(e), calls = sys.calls(),
    source_fingerprints = trial_batch_source_fingerprints(tsah_source_files("all")),
    statistical_decision_assigned = FALSE), file.path(out, "regression_error.rds"))
  stop(e)
})
