# One stable-baseline H1 fixture for the four methods in manuscript Section 7.
# Each method retains its own audit. The summary uses actual method outputs.
.aim1_debug_row <- function(method, config, trial, initial_cc, analysis,
                           checkpoint = NA_integer_, lock_n = NA_integer_,
                           n_locked = 0L, planning_ess = NA_real_, lock_ess = NA_real_) {
  n_e <- sum(trial$arm == "E")
  n_cc <- sum(trial$arm == "CC")
  stopifnot(n_e == config$M, n_e + n_cc == nrow(trial))
  data.frame(method = method, initial_cc = initial_cc, checkpoint_stage2_n = checkpoint,
    lock_stage2_n = lock_n, final_e = n_e, final_cc = n_cc, stage2_total = n_e + n_cc,
    cc_saved_vs_rct = config$M - n_cc, n_locked_ec = n_locked,
    planning_ess = planning_ess, lock_ess = lock_ess, final_ec_ess = analysis$ess_final,
    ate = analysis$estimate, se = analysis$se, ci_lower = analysis$ci_lower,
    ci_upper = analysis$ci_upper, p_one_sided = analysis$p_one_sided, phi2 = analysis$phi2,
    analysis_branch = analysis$analysis_branch, analysis_status = analysis$analysis_status)
}

.aim1_checkpoint_row <- function(method, config, result) {
  i <- result$implementation
  trigger <- i$allocation$trigger_index
  .aim1_debug_row(method, config, result$outcomes$trial, result$plan$n_cc_plan,
    result$analysis, checkpoint = trigger,
    lock_n = i$operation$n_e + i$operation$n_cc, n_locked = nrow(i$locked_ec),
    planning_ess = result$plan$planning_ess, lock_ess = i$operation$ess)
}

run_aim1_four_method_debug <- function(run_id) {
  .batch4_string(run_id, "run_id")
  base <- "results/batch8_pilot/20261027_batch8"
  inputs <- file.path(base, c("stage2/packet01__H1__B100.rds",
    "source_banks/packet01__working__prediction01.rds"))
  hashes <- unname(tools::md5sum(inputs))
  stopifnot(identical(hashes, c("8c3bf58647c6c200735b38b72bfe374e",
                               "73ae56776d4ca01d05b4ee09ee15e198")))
  frozen <- readRDS(inputs[1L])$value
  config <- frozen$config
  validate_prototype_config(config)
  require_prototype_dependencies()
  stopifnot(isTRUE(frozen$test_only), frozen$run_status == "completed", config$scenario == "H1",
    all(c(config$n_S, config$x, config$M, config$n_H, config$lambda, config$B, config$B_boot,
          config$alpha_star) == c(68, 41, 140, 230, .5, 100, 100, .05)))

  root_path <- file.path("results", "aim1_four_method_debug", run_id)
  method_dirs <- file.path("results",
    c("planning_only_debug", "matching_stage2_debug", "rct_only_debug"), run_id)
  root <- .complete_audit_directory(root_path)
  for (path in method_dirs) .complete_audit_directory(path)
  if (!dir.create(root, recursive = TRUE)) stop("Could not create four-method audit directory.")
  method_paths <- c(file.path(root_path, "support_result.rds"), file.path(method_dirs, "result.rds"))
  methods <- c("support", "planning_only", "matching", "rct_only")
  provenance <- list(mode = "aim1_four_method_debug", test_only = TRUE,
    baseline_profile = "stable", independent_baseline_packets = 1L,
    inputs = data.frame(path = inputs, md5 = hashes), config = config,
    methods = data.frame(method = methods, path = method_paths),
    support_randomness = "exact replay of the frozen Batch 8 support streams",
    outcome_pairing_reference = "original Batch 8 support audit",
    runtime = .batch4_environment(),
    source_files = trial_batch_source_fingerprints(c(tsah_source_files("all"),
      "development/debug/planning_only_debug.R", "development/debug/matching_stage2_debug.R",
      "development/debug/rct_only_debug.R", "development/debug/aim1_four_method_debug.R",
      "scripts/run/run_aim1_four_method_debug.R")))
  .batch4_rds(provenance, file.path(root, "run_plan.rds"))

  completed <- character()
  started <- proc.time()[["elapsed"]]
  current <- "support"
  tryCatch({
    support <- .pilot8_stage2(frozen$data, frozen$plan, config, frozen$streams)
    stopifnot(identical(support$outcomes, frozen$outcomes),
      identical(support$implementation$allocation, frozen$implementation$allocation),
      identical(support$analysis$locked_ids, frozen$analysis$locked_ids),
      identical(support$analysis$bootstrap_indices, frozen$analysis$bootstrap_indices),
      identical(support$analysis$estimate, frozen$analysis$estimate))
    .batch4_rds(support, method_paths[1L])
    completed <- c(completed, current)
    current <- "planning_only"
    planning <- run_planning_only_debug(run_id)
    completed <- c(completed, current)
    current <- "matching"
    matching <- run_matching_stage2_debug(run_id)
    completed <- c(completed, current)
    current <- "rct_only"
    rct <- run_rct_only_debug(run_id)
    completed <- c(completed, current)
    current <- "summary"

    comparison <- rbind(
      .aim1_checkpoint_row("support", config, support),
      .aim1_debug_row("planning_only", config, planning$outcomes$trial, frozen$plan$n_cc_plan,
        planning$analysis, lock_n = nrow(planning$baseline_trial),
        n_locked = nrow(planning$lock$locked_ec), planning_ess = frozen$plan$planning_ess,
        lock_ess = planning$lock$ess),
      .aim1_checkpoint_row("matching", config, matching),
      .aim1_debug_row("rct_only", config, rct$trial, config$M, rct$analysis))
    stopifnot(identical(comparison$method, methods),
      comparison$analysis_branch[4L] == "cc_only",
      all(is.na(comparison[4L, c("planning_ess", "lock_ess", "final_ec_ess")])),
      identical(unname(tools::md5sum(inputs)), hashes))
    index <- data.frame(method = methods, path = method_paths,
                        md5 = unname(tools::md5sum(method_paths)))
    stopifnot(!anyNA(index$md5))
    .batch4_csv(comparison, file.path(root, "comparison.csv"))
    .batch4_csv(index, file.path(root, "audit_index.csv"))
    .batch4_json(list(status = "completed", test_only = TRUE, method_stage2_executions = 4L,
      independent_baseline_packets = 1L, new_baseline_packets = 0L,
      new_prediction_draws = 0L, complete_two_stage_trials = 0L,
      formal_simulation_executions = 0L, formal_calibration_executions = 0L,
      formal_validation_executions = 0L, elapsed_sec = proc.time()[["elapsed"]] - started),
      file.path(root, "run_status.json"))
    invisible(comparison)
  }, error = function(e) {
    .batch4_rds(list(stage = current, completed_methods = completed,
      error = conditionMessage(e), support_partial = e$pilot_partial_context,
      support_events = e$pilot_audit, statistical_decision_assigned = FALSE),
      file.path(root, "failure.rds"))
    stop(e)
  })
}
