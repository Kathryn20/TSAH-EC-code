# Matching-based comparator, manuscript 3862145 Supplement, matching_alternative.
# All changes to EC selection live in this debug workflow.

# Reuse the frozen scores and fitting object; only the EC pool changes by draw.
.matching_saved_plan <- function(bank, historical, config, audit) {
  refs <- head(bank$predictive_scores, config$B)
  stopifnot(length(refs) == config$B, all(lengths(refs) == config$M))
  draws <- data.frame(draw_id = seq_len(config$B), n_ec_unique = NA_integer_,
    ess = NA_real_, available = FALSE, state = "unavailable", reason = NA_character_)
  matches <- weights <- draw_ids <- vector("list", config$B)
  if (nrow(historical)) {
    scores <- tryCatch(prototype_source_scores(bank$fit, historical)$logit,
      tsah_numerical_failure = identity)
    if (inherits(scores, "tsah_numerical_failure")) {
      draws$reason[] <- conditionMessage(scores)
    }
    for (b in if (is.numeric(scores)) seq_along(refs) else integer()) {
      draw <- tryCatch({
        selected <- .matching_ec_indices(refs[[b]], scores, historical$id,
          bank$score_radius, "matching_planning")
        matches[[b]] <- selected$matches
        draw_ids[[b]] <- historical$id[selected$index]
        draws$n_ec_unique[b] <- length(selected$index)
        if (length(selected$index)) {
          weights[[b]] <- source_odds_weights(bank$fit,
            historical[selected$index, , drop = FALSE], config, "matching_planning", audit)
          weights[[b]]$ess
        } else 0
      }, tsah_numerical_failure = identity)
      if (inherits(draw, "tsah_numerical_failure")) {
        draws$reason[b] <- conditionMessage(draw)
      } else {
        draws$ess[b] <- draw
        draws$available[b] <- TRUE
        draws$state[b] <- if (draws$n_ec_unique[b]) "weighted_pool" else "empty_pool"
      }
    }
    ess <- tryCatch(prototype_summarize_ess(draws, config),
      tsah_numerical_failure = function(e) NA_real_)
  } else {
    draws <- draws[FALSE, , drop = FALSE]
    matches <- weights <- draw_ids <- list()
    ess <- 0
  }
  status <- if (!nrow(historical)) "empty_history" else if (is.na(ess)) "numerical_fallback" else "available"
  credit <- if (is.na(ess)) 0 else ess
  plan <- list(planning_ess = ess, ec_credit = credit,
    n_cc_plan = prototype_cc_requirement(config$M, config$rho_min, credit),
    status = status, reason = unique(stats::na.omit(draws$reason)),
    score_radius = bank$score_radius, fit = bank$fit, predictive_scores = refs,
    draws = draws, draw_ids = draw_ids, matches = matches, draw_weights = weights)
  audit_event(audit, "matching_planning", "plan_completed",
    plan[c("planning_ess", "ec_credit", "n_cc_plan", "status", "reason")])
  plan
}

# Follow the existing oracle pilot's lexical adapter pattern. Only these two
# call-local function copies see a different selector. Both original bodies,
# the global bindings, and all recruitment/review/recovery rules are preserved.
.matching_stage2 <- function(data, plan, config, streams, audit) {
  selected <- NULL
  radius_used <- NA_real_
  reassess <- reassess_lock_topup
  screening <- new.env(parent = environment(reassess))
  screening$prototype_support_indices <- function(reference, historical, radius, stage) {
    selected <<- .matching_ec_indices(reference, historical, data$historical$id, radius, stage)
    radius_used <<- radius
    selected$index
  }
  environment(reassess) <- screening
  implement <- implement_stage2
  engine <- new.env(parent = environment(implement))
  engine$reassess_lock_topup <- reassess
  environment(implement) <- engine
  out <- implement(data, plan, config, streams, audit)
  if (!is.null(selected)) {
    checkpoint_ids <- data$trial_candidates$id[seq_len(out$allocation$trigger_index)]
    stopifnot(nrow(selected$matches) == length(checkpoint_ids),
      identical(data$historical$id[selected$index], out$locked_ec$id))
    selected$matches$reference_id <- checkpoint_ids
  }
  out$checkpoint_matching <- selected
  out$checkpoint_radius <- radius_used
  out
}

# Pair actual IDs and arms after lock. Trial rows with no saved same-arm outcome
# receive new H1 draws; the historical table keeps its original observed Y.
.matching_pair_outcomes <- function(trial, historical, main, config, streams, audit) {
  original <- main$outcomes$trial
  index <- match(trial$id, original$id)
  h_index <- match(historical$id, main$outcomes$historical$id)
  present <- !is.na(index)
  fields <- c("id", config$covariates)
  same_fields <- function(a, b) all(vapply(fields, function(nm) identical(a[[nm]], b[[nm]]), logical(1)))
  if (anyNA(h_index) ||
      !same_fields(trial[present, , drop = FALSE], original[index[present], , drop = FALSE]) ||
      !same_fields(historical, main$outcomes$historical[h_index, , drop = FALSE])) {
    stop("Paired baseline data or historical IDs differ from the main audit.")
  }
  main_arm <- original$arm[index]
  reuse <- present & trial$arm == main_arm
  y <- original$Y[index]
  if (any(!reuse)) {
    generated <- draw_prototype_outcomes(list(trial = trial[!reuse, , drop = FALSE]),
      historical[FALSE, , drop = FALSE], main$data$truth, config, streams)
    stopifnot(identical(trial$id[!reuse], generated$trial$id), !nrow(generated$historical))
    y[!reuse] <- generated$trial$Y
  }
  trial$Y <- y
  historical <- main$outcomes$historical[h_index, , drop = FALSE]
  trial_sources <- ifelse(reuse, "reused_same_id_and_arm",
    ifelse(present, "new_H1_changed_arm", "new_H1_new_id"))
  pairing <- rbind(
    data.frame(id = trial$id, cohort = "randomized", main_arm = main_arm,
      matching_arm = trial$arm, outcome_source = trial_sources, Y = y),
    data.frame(id = historical$id, cohort = "historical", main_arm = NA_character_,
      matching_arm = NA_character_, outcome_source = "reused_historical_by_id", Y = historical$Y))
  audit_event(audit, "matching_outcomes", "outcomes_paired_after_lock",
    list(trial_reused = sum(reuse), trial_changed_arm = sum(present & !reuse),
      trial_new_id = sum(!present), historical_reused = nrow(historical)))
  list(trial = trial, historical = historical, pairing = pairing)
}

.matching_comparison_row <- function(method, plan, implementation, a) {
  op <- implementation$operation
  data.frame(method = method, planning_ess = plan$planning_ess, initial_cc = plan$n_cc_plan,
    checkpoint = implementation$allocation$trigger_index, checkpoint_e = op$n_e,
    checkpoint_cc = op$n_cc, n_locked = nrow(implementation$locked_ec),
    ec_eligible = implementation$ec_eligible, operational_ess = op$ess,
    operational_cc_required = op$n_cc_req, cc_top_up = op$n_cc_final - plan$n_cc_plan,
    final_e = sum(implementation$trial$arm == "E"), final_cc = op$n_cc_final,
    final_ess = a$ess_final, ate = a$estimate, se = a$se, ci_lower = a$ci_lower,
    ci_upper = a$ci_upper, p_one_sided = a$p_one_sided, phi2 = a$phi2,
    analysis_branch = a$analysis_branch, analysis_status = a$analysis_status)
}

run_matching_stage2_debug <- function(run_id) {
  .batch4_string(run_id, "run_id")
  batch8 <- "results/batch8_pilot/20261027_batch8"
  files <- file.path(batch8, c("stage2/packet01__H1__B100.rds",
    "source_banks/packet01__working__prediction01.rds"))
  hashes <- unname(tools::md5sum(files))
  if (!identical(hashes, c("8c3bf58647c6c200735b38b72bfe374e",
                           "73ae56776d4ca01d05b4ee09ee15e198"))) {
    stop("The frozen Batch 8 artifacts are missing or have different fingerprints.")
  }
  input <- readRDS(files[1L])
  bank_input <- readRDS(files[2L])
  main <- input$value
  bank <- bank_input$value
  config <- main$config
  validate_prototype_config(config)
  require_prototype_dependencies()
  stopifnot(input$task_id == "packet01__H1__B100", input$status == "completed",
    bank_input$task_id == "packet01__working__prediction01", bank_input$status == "completed",
    isTRUE(main$test_only), main$run_status == "completed", config$scenario == "H1",
    all(c(config$n_S, config$x, config$M, config$n_H, config$B, config$B_boot) ==
      c(68, 41, 140, 230, 100, 100)), config$alpha_star == .05,
    bank$pilot_method == "working", bank$B_max == 250L,
    identical(serialize(main$plan$fit, NULL), serialize(bank$fit, NULL)),
    identical(main$plan$score_radius, bank$score_radius),
    identical(main$plan$predictive_scores, head(bank$predictive_scores, config$B)),
    nrow(main$data$stage1) == config$n_S, nrow(main$data$historical) == config$n_H)
  seed <- 202611032L
  config$seed <- seed
  config$run_type <- "fixed_input_matching_debug"
  shared <- main$streams[c("allocation_initial", "allocation_remaining")]
  fresh <- make_prototype_streams(seed)[c("trial_outcomes", "historical_outcomes",
    "bootstrap_hybrid", "bootstrap_cc")]
  key <- function(x) unname(vapply(x, paste, character(1L), collapse = ":"))
  stopifnot(!anyDuplicated(key(c(shared, fresh))),
    !any(key(fresh) %in% key(main$streams)))
  root <- .complete_audit_directory(file.path("results", "matching_stage2_debug", run_id))
  if (!dir.create(root, recursive = TRUE)) stop("Could not create the new audit directory.")
  provenance <- list(mode = config$run_type, test_only = TRUE,
    inputs = data.frame(path = files, md5 = hashes),
    shared_components = c("stage1_baseline", "historical_baseline", "trial_candidate_order",
      "working_planning_fit", "planning_radius", "first_100_normal_draws",
      "allocation_initial_state", "allocation_remaining_state"),
    manuscript_commit = config$manuscript_commit, config = config, debug_seed = seed,
    shared_streams = shared, new_streams = fresh,
    source_files = trial_batch_source_fingerprints(c(tsah_source_files("simulation"),
      "development/debug/matching_selector.R", "development/debug/matching_stage2_debug.R",
      "scripts/run/run_matching_stage2_debug.R")))
  .batch4_rds(provenance, file.path(root, "run_plan.rds"))
  .batch4_csv(data.frame(component = names(c(shared, fresh)), rng_state = key(c(shared, fresh)),
    use = c("shared_initial_allocation", "shared_remaining_allocation", "new_trial_outcomes",
      "zero_history_rows", "new_hybrid_bootstrap", "new_cc_bootstrap_if_needed")),
    file.path(root, "rng_streams.csv"))
  audit <- new_prototype_audit(config)
  started <- proc.time()[["elapsed"]]
  tryCatch({
    data <- main$data[c("stage1", "historical", "trial_candidates")]
    historical <- prototype_baseline_view(data$historical, config)
    plan <- .matching_saved_plan(bank, historical, config, audit)
    implementation <- .matching_stage2(data, plan, config, shared, audit)
    ids <- implementation$locked_ec$id
    review <- list(eligible = implementation$ec_eligible, reason = "synthetic_sources_harmonized_by_DGP",
      provenance = "matching_debug_explicit_final_DGP_assumption_not_clinical_review",
      reviewed_ids = ids, review_stage = "final", outcome_blind = TRUE)
    audit_event(audit, "matching_final_review", "fixed_before_outcome_pairing", review)
    outcomes <- .matching_pair_outcomes(implementation$trial, historical, main, config, fresh, audit)
    index <- match(ids, outcomes$historical$id)
    stopifnot(!anyNA(index))
    locked <- outcomes$historical[index, , drop = FALSE]
    analysis <- analyze_locked_stage2(outcomes$trial, locked, ids, config$M, config, fresh,
      n_cc_final = implementation$operation$n_cc_final,
      operational_eligible = implementation$ec_eligible, final_review = review, audit = audit)
    stopifnot(identical(analysis$locked_ids, ids), identical(unname(tools::md5sum(files)), hashes))

    comparison <- rbind(.matching_comparison_row("main_saved_audit",
      main$plan, main$implementation, main$analysis),
      .matching_comparison_row("matching_debug", plan, implementation, analysis))
    main_ids <- main$implementation$locked_ec$id
    union_ids <- union(main_ids, ids)
    membership <- data.frame(id = union_ids, main_locked = union_ids %in% main_ids,
                             matching_locked = union_ids %in% ids)
    result <- list(provenance = provenance, baselines = data, plan = plan,
      implementation = implementation, outcomes = outcomes, locked_outcomes = locked,
      final_review = review, analysis = analysis, events = audit$events,
      comparison = comparison, membership = membership)
    .batch4_rds(result, file.path(root, "result.rds"))
    .batch4_csv(comparison, file.path(root, "comparison.csv"))
    .batch4_csv(membership, file.path(root, "locked_ec_membership.csv"))
    .batch4_csv(plan$draws, file.path(root, "planning_draws.csv"))
    .batch4_csv(outcomes$pairing, file.path(root, "outcome_pairing.csv"))
    .batch4_csv(analysis$weights, file.path(root, "final_weights.csv"))
    .batch4_csv(analysis$bootstrap, file.path(root, "bootstrap_draws.csv"))
    .batch4_json(audit$events, file.path(root, "audit_events.json"))
    .batch4_json(list(status = "completed", test_only = TRUE, main_trials_executed = 0L,
      matching_stage2_executed = 1L, new_prediction_draws = 0L, formal_simulation_executed = 0L,
      formal_calibration_executed = 0L, formal_validation_executed = 0L,
      elapsed_sec = proc.time()[["elapsed"]] - started, runtime = .batch4_environment()),
      file.path(root, "run_status.json"))
    invisible(result)
  }, error = function(e) {
    .batch4_rds(list(error = conditionMessage(e), events = audit$events,
      statistical_decision_assigned = FALSE), file.path(root, "failure.rds"))
    stop(e)
  })
}
