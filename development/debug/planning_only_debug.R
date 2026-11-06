# Single fixed-input comparator from manuscript 3862145, Section 7.
# The caller supplies the completed initial allocation and baseline-only data.
.planning_only_lock <- function(trial, historical, config, audit) {
  screened <- historical[FALSE, , drop = FALSE]
  radius <- NA_real_
  weights <- review <- NULL
  result <- tryCatch({
    if (nrow(historical)) {
      fit <- fit_prototype_source(trial, historical, config, "planning_only_lock", audit)
      z_trial <- prototype_source_scores(fit, trial)$logit
      z_history <- prototype_source_scores(fit, historical)$logit
      radius <- prototype_support_radius(z_trial, z_history, "planning_only_lock")
      index <- prototype_support_indices(z_trial, z_history, radius, "planning_only_lock")
      screened <- historical[index, , drop = FALSE]
    }
    audit_event(audit, "planning_only_lock", "ec_screened",
      list(ids = screened$id, radius = radius, outcome_information_used = FALSE))
    review <- .resolve_operational_ec_review(screened, list(
      eligible = TRUE, reason = "synthetic_sources_harmonized_by_DGP",
      provenance = "planning_only_debug_DGP_assumption_not_clinical_review",
      reviewed_ids = screened$id, review_stage = "operational", outcome_blind = TRUE),
      audit)
    if (!review$eligible) {
      list(ess = 0, eligible = FALSE, status = review$status, reason = review$reason)
    } else {
      weights <- source_odds_weights(fit, screened, config, "planning_only_lock", audit)
      list(ess = weights$ess, eligible = TRUE, status = "available", reason = NULL)
    }
  }, tsah_numerical_failure = function(e) {
    list(ess = NA_real_, eligible = FALSE, status = "numerical_fallback",
         reason = conditionMessage(e))
  })
  audit_event(audit, "planning_only_lock", "ec_locked",
    c(list(ids = screened$id, outcome_information_used = FALSE), result))
  c(list(locked_ec = screened, radius = radius, weights = weights, review = review), result)
}

# Reuse saved outcomes only for unchanged assignments; use the existing DGP for
# changed assignments after lock. The empty history frame requests no new Y.
.planning_only_pair_outcomes <- function(trial, historical, main, config, streams, audit) {
  original <- main$outcomes$trial
  old_index <- match(trial$id, original$id)
  h_index <- match(historical$id, main$outcomes$historical$id)
  if (anyNA(old_index) || anyNA(h_index)) stop("Cannot pair all patient IDs to the main audit.")
  old <- original[old_index, , drop = FALSE]
  hist <- main$outcomes$historical[h_index, , drop = FALSE]
  fields <- c("id", config$covariates)
  if (!identical(trial[fields], old[fields]) ||
      !identical(historical[fields], hist[fields])) {
    stop("Baseline data changed under an existing patient ID.")
  }
  changed <- trial$arm != old$arm
  trial$Y <- old$Y
  if (any(changed)) {
    updated <- draw_prototype_outcomes(list(trial = trial[changed, names(trial) != "Y", drop = FALSE]),
      historical[FALSE, , drop = FALSE], main$data$truth, config, streams)
    stopifnot(identical(updated$trial$id, trial$id[changed]), !nrow(updated$historical))
    trial$Y[changed] <- updated$trial$Y
  }
  pairing <- rbind(
    data.frame(id = trial$id, cohort = "randomized", main_arm = old$arm,
      planning_only_arm = trial$arm, changed_arm = changed,
      outcome_source = ifelse(changed, "new_H1_draw", "reused_same_id_and_arm"), Y = trial$Y),
    data.frame(id = hist$id, cohort = "historical", main_arm = NA_character_,
      planning_only_arm = NA_character_, changed_arm = FALSE,
      outcome_source = "reused_historical_by_id", Y = hist$Y))
  audit_event(audit, "planning_only_outcomes", "outcomes_paired_after_lock",
    list(trial_reused = sum(!changed), trial_redrawn = sum(changed), historical_reused = nrow(hist)))
  list(trial = trial, historical = hist, pairing = pairing)
}

run_planning_only_debug <- function(run_id) {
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
    all(c(config$n_S, config$x, config$M, config$n_H, config$B, config$B_boot) ==
      c(68, 41, 140, 230, 100, 100)), config$alpha_star == .05,
    main$plan$n_cc_plan == 59L, main$implementation$operation$n_cc_final == 59L)
  labels <- main$implementation$allocation$initial
  stopifnot(length(labels) == 199L, all(labels %in% c("E", "CC")),
    sum(labels == "E") == config$M, sum(labels == "CC") == main$plan$n_cc_plan,
    nrow(main$data$trial_candidates) >= length(labels), nrow(main$data$historical) == config$n_H)
  config$run_type <- "fixed_input_planning_only_debug"
  seed <- 202611031L
  config$seed <- seed
  streams <- make_prototype_streams(seed)[c("trial_outcomes", "historical_outcomes",
    "bootstrap_hybrid", "bootstrap_cc")]
  state_key <- function(states) vapply(states, paste, character(1L), collapse = ":")
  stopifnot(!anyDuplicated(state_key(streams)),
    !any(state_key(streams) %in% state_key(main$streams)))
  root <- .complete_audit_directory(file.path("results", "planning_only_debug", run_id))
  if (!dir.create(root, recursive = TRUE)) stop("Could not create the new audit directory.")
  provenance <- list(mode = config$run_type, test_only = TRUE, input = input,
    input_md5 = fingerprint, manuscript_commit = config$manuscript_commit,
    input_seed = main$config$seed, config = config, planning_ess = main$plan$planning_ess,
    n_cc_plan = main$plan$n_cc_plan,
    initial_allocation = labels, debug_seed = seed, streams = streams,
    source_files = trial_batch_source_fingerprints(c(tsah_source_files("design"),
      "R/simulation/data_generation.R", "R/simulation/simulation_audit.R",
      "R/simulation/simulation_replicates.R", "R/load_trial_runtime.R",
      "development/debug/planning_only_debug.R", "scripts/run/run_planning_only_debug.R")))
  .batch4_rds(provenance, file.path(root, "run_plan.rds"))
  .batch4_csv(data.frame(component = names(streams), rng_state = unname(state_key(streams)),
    use = c("changed_trial_arms_only", "zero_history_rows", "hybrid", "cc_only_if_needed")),
    file.path(root, "rng_streams.csv"))
  audit <- new_prototype_audit(config)
  started <- proc.time()[["elapsed"]]
  tryCatch({
    trial <- prototype_baseline_view(main$data$trial_candidates[seq_along(labels), ], config)
    trial$arm <- labels
    historical <- prototype_baseline_view(main$data$historical, config)
    stopifnot(!"Y" %in% names(trial), !"Y" %in% names(historical),
              !any(trial$id %in% historical$id))
    audit_event(audit, "planning_only_recruitment", "enrollment_completed",
      list(n_e = sum(labels == "E"), n_cc = sum(labels == "CC"),
           interim_reassessment = FALSE, outcome_information_used = FALSE))
    lock <- .planning_only_lock(trial, historical, config, audit)
    locked_ids <- lock$locked_ec$id
    final_review <- list(eligible = lock$eligible, reason = "synthetic_sources_harmonized_by_DGP",
      provenance = "planning_only_debug_explicit_final_DGP_assumption_not_clinical_review",
      reviewed_ids = locked_ids, review_stage = "final", outcome_blind = TRUE)
    audit_event(audit, "planning_only_final_review", "fixed_before_outcome_pairing", final_review)
    outcomes <- .planning_only_pair_outcomes(trial, historical, main, config, streams, audit)
    index <- match(locked_ids, outcomes$historical$id)
    stopifnot(!anyNA(index))
    locked_outcomes <- outcomes$historical[index, , drop = FALSE]
    stopifnot(identical(locked_outcomes$id, locked_ids))
    analysis <- analyze_locked_stage2(outcomes$trial, locked_outcomes, locked_ids, config$M,
      config, streams, n_cc_final = main$plan$n_cc_plan, operational_eligible = lock$eligible,
      final_review = final_review, audit = audit)
    stopifnot(identical(analysis$locked_ids, locked_ids), identical(outcomes$trial$arm, labels),
      identical(unname(tools::md5sum(input)), fingerprint))

    op <- main$implementation$operation
    main_ids <- main$implementation$locked_ec$id
    row <- function(method, timing, n_e, n_cc, ids, eligible, ess, a) {
      data.frame(method = method, lock_timing = timing, lock_e = n_e, lock_cc = n_cc,
        n_locked = length(ids), ec_eligible = eligible, lock_ess = ess, final_e = config$M,
        final_cc = main$plan$n_cc_plan, planning_ess = main$plan$planning_ess,
        final_ess = a$ess_final, ate = a$estimate, se = a$se, ci_lower = a$ci_lower,
        ci_upper = a$ci_upper, p_one_sided = a$p_one_sided, phi2 = a$phi2,
        analysis_branch = a$analysis_branch, analysis_status = a$analysis_status)
    }
    comparison <- rbind(
      row("main_saved_audit", "first_checkpoint", op$n_e, op$n_cc, main_ids,
        op$ec_eligible, op$ess, main$analysis),
      row("planning_only_debug", "end_of_recruitment", sum(labels == "E"), sum(labels == "CC"),
        locked_ids, lock$eligible, lock$ess, analysis))
    ids <- union(main_ids, locked_ids)
    membership <- data.frame(id = ids, main_locked = ids %in% main_ids,
                             planning_only_locked = ids %in% locked_ids)
    audit_result <- list(provenance = provenance, original_plan = main$plan,
      baseline_trial = trial, baseline_historical = historical, outcomes = outcomes,
      lock = lock, locked_outcomes = locked_outcomes, final_review = final_review,
      analysis = analysis, events = audit$events, comparison = comparison, membership = membership)
    .batch4_rds(audit_result, file.path(root, "result.rds"))
    .batch4_csv(comparison, file.path(root, "comparison.csv"))
    .batch4_csv(membership, file.path(root, "locked_ec_membership.csv"))
    .batch4_csv(outcomes$pairing, file.path(root, "outcome_pairing.csv"))
    if (!is.null(lock$weights)) {
      .batch4_csv(data.frame(id = lock$weights$ids, raw_weight = lock$weights$raw,
        weight = lock$weights$weights), file.path(root, "lock_weights.csv"))
    }
    .batch4_csv(analysis$weights, file.path(root, "final_weights.csv"))
    .batch4_csv(analysis$bootstrap, file.path(root, "bootstrap_draws.csv"))
    .batch4_json(audit$events, file.path(root, "audit_events.json"))
    .batch4_json(list(status = "completed", test_only = TRUE, input_md5 = fingerprint,
      main_trials_executed = 0L, planning_only_stage2_executed = 1L,
      formal_simulation_executed = 0L,
      formal_calibration_executed = 0L, formal_validation_executed = 0L,
      elapsed_sec = proc.time()[["elapsed"]] - started, runtime = .batch4_environment()),
      file.path(root, "run_status.json"))
    invisible(audit_result)
  }, error = function(e) {
    .batch4_rds(list(error = conditionMessage(e), events = audit$events,
      statistical_decision_assigned = FALSE), file.path(root, "failure.rds"))
    stop(e)
  })
}
