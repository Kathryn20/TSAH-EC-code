# Fixed-input randomized-only benchmark for the stable Aim 1 comparison.
# The input supplies baseline candidates and matching randomized outcomes only.
run_rct_only_debug <- function(run_id) {
  .batch4_string(run_id, "run_id")
  input <- "results/batch8_pilot/20261027_batch8/stage2/packet01__H1__B100.rds"
  fingerprint <- unname(tools::md5sum(input))
  if (!identical(fingerprint, "8c3bf58647c6c200735b38b72bfe374e")) {
    stop("The frozen Batch 8 audit is missing or has a different fingerprint.")
  }
  checkpoint <- readRDS(input)
  main <- checkpoint$value
  config <- main$config
  validate_prototype_config(config)
  require_prototype_dependencies()
  stopifnot(identical(checkpoint$task_id, "packet01__H1__B100"), checkpoint$status == "completed",
    isTRUE(main$test_only), main$run_status == "completed", config$scenario == "H1",
    all(c(config$n_S, config$x, config$M, config$B_boot) == c(68L, 41L, 140L, 100L)),
    config$alpha_star == .05, nrow(main$data$trial_candidates) >= 2L * config$M)

  root <- .complete_audit_directory(file.path("results", "rct_only_debug", run_id))
  config$run_type <- "fixed_input_rct_only_debug"
  config$n_H <- 0L
  config$seed <- 202611033L
  fresh <- make_prototype_streams(config$seed)[c("trial_outcomes", "historical_outcomes",
    "bootstrap_hybrid", "bootstrap_cc")]
  streams <- c(main$streams["allocation_initial"], fresh)
  state_key <- function(states) unname(vapply(states, paste, character(1L), collapse = ":"))
  stopifnot(!anyDuplicated(state_key(streams)), !any(state_key(fresh) %in% state_key(main$streams)))
  provenance <- list(mode = config$run_type, test_only = TRUE, input = input,
    input_md5 = fingerprint, manuscript_commit = config$manuscript_commit,
    input_seed = main$config$seed, config = config, streams = streams,
    outcome_pairing = "Reuse randomized outcomes for unchanged ID and arm only.",
    ec_ess_status = "not_applicable_no_ec_by_design",
    source_files = trial_batch_source_fingerprints(c(tsah_source_files("simulation"),
      "development/debug/rct_only_debug.R", "scripts/run/run_rct_only_debug.R")))
  if (!dir.create(root, recursive = TRUE)) stop("Could not create the new audit directory.")
  .batch4_rds(provenance, file.path(root, "run_plan.rds"))
  .batch4_csv(data.frame(component = names(streams), rng_state = state_key(streams),
    use = c("shared_initial_allocation", "changed_or_new_trial_rows", "zero_history_rows",
      "reserved_unused_hybrid_bootstrap", "new_cc_bootstrap")), file.path(root, "rng_streams.csv"))

  audit <- new_prototype_audit(config)
  started <- proc.time()[["elapsed"]]
  tryCatch({
    trial <- prototype_baseline_view(
      main$data$trial_candidates[seq_len(2L * config$M), , drop = FALSE], config)
    empty_ec <- trial[FALSE, , drop = FALSE]
    trial$arm <- design_initial_allocation(config$M, config$M, streams$allocation_initial)
    stopifnot(sum(trial$arm == "E") == config$M, sum(trial$arm == "CC") == config$M)
    audit_event(audit, "rct_only_recruitment", "enrollment_completed",
      list(n_e = config$M, n_cc = config$M, outcome_information_used = FALSE,
        ec_planning_performed = FALSE, interim_reassessment_performed = FALSE))

    original <- main$outcomes$trial
    old_index <- match(trial$id, original$id)
    present <- !is.na(old_index)
    old <- original[old_index[present], , drop = FALSE]
    fields <- c("id", config$covariates)
    if (!all(vapply(fields, function(nm) identical(trial[[nm]][present], old[[nm]]), logical(1L)))) {
      stop("Paired randomized baseline data differ from the frozen audit.")
    }
    main_arm <- original$arm[old_index]
    reused <- present & trial$arm == main_arm
    outcomes <- original$Y[old_index]
    if (any(!reused)) {
      generated <- draw_prototype_outcomes(list(trial = trial[!reused, , drop = FALSE]),
        empty_ec, main$data$truth, config, streams)
      stopifnot(identical(generated$trial$id, trial$id[!reused]), !nrow(generated$historical))
      outcomes[!reused] <- generated$trial$Y
    }
    trial$Y <- outcomes
    pairing <- data.frame(id = trial$id, main_arm = main_arm, rct_only_arm = trial$arm,
      outcome_source = ifelse(reused, "reused_same_id_and_arm",
        ifelse(present, "new_H1_changed_arm", "new_H1_new_id")), Y = trial$Y)
    audit_event(audit, "rct_only_outcomes", "randomized_outcomes_paired",
      list(trial_reused = sum(reused), trial_changed_arm = sum(present & !reused),
        trial_new_id = sum(!present), historical_used = 0L))

    empty_ec$Y <- integer()
    analysis <- analyze_locked_stage2(trial, empty_ec, character(), config$M, config, streams,
      n_cc_final = config$M, operational_eligible = FALSE, audit = audit)
    stopifnot(identical(analysis$analysis_branch, "cc_only"), !length(analysis$locked_ids),
      is.na(analysis$ess_final), identical(unname(tools::md5sum(input)), fingerprint))

    result <- list(provenance = provenance, trial = trial, pairing = pairing,
      truth = main$data$truth, analysis = analysis, events = audit$events)
    .batch4_rds(result, file.path(root, "result.rds"))
    .batch4_csv(pairing, file.path(root, "outcome_pairing.csv"))
    .batch4_csv(analysis$bootstrap, file.path(root, "bootstrap_draws.csv"))
    .batch4_json(audit$events, file.path(root, "audit_events.json"))
    .batch4_json(list(status = "completed", test_only = TRUE, input_md5 = fingerprint,
      rct_only_stage2_executed = 1L, new_prediction_draws = 0L, n_e = config$M, n_cc = config$M,
      n_locked_ec = 0L, ec_ess_status = provenance$ec_ess_status,
      formal_simulation_executed = 0L, formal_calibration_executed = 0L,
      formal_validation_executed = 0L, elapsed_sec = proc.time()[["elapsed"]] - started,
      runtime = .batch4_environment()), file.path(root, "run_status.json"))
    invisible(result)
  }, error = function(e) {
    .batch4_rds(list(error = conditionMessage(e), events = audit$events,
      statistical_decision_assigned = FALSE), file.path(root, "failure.rds"))
    stop(e)
  })
}
