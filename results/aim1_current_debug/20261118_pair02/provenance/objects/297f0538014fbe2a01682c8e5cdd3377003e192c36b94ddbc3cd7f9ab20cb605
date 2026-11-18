# Stage 2 comparator simulation adapters; shared rules stay in R/design.
# Inputs: pre-generated baselines and frozen plans. Outputs: recruitment/lock records.

# Purpose: apply the common checkpoint/lock/top-up engine with matching alone.
# Input/output: implement_stage2 contract, plus checkpoint match details.
# Local function copies preserve common globals and outcome-blind recovery.
aim1_implement_matching <- function(data, plan, config, streams, audit = NULL) {
  selected <- NULL
  radius_used <- NA_real_
  history <- prototype_baseline_view(data$historical, config)
  reassess <- reassess_lock_topup
  screening <- new.env(parent = environment(reassess))
  screening$prototype_support_indices <- function(reference, historical, radius, stage) {
    selected <<- .matching_ec_indices(reference, historical, history$id, radius, stage)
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
    if (nrow(selected$matches) != length(checkpoint_ids) ||
        !identical(history$id[selected$index], out$locked_ec$id)) {
      stop("Checkpoint matching and the immutable lock disagree.", call. = FALSE)
    }
    selected$matches$reference_id <- checkpoint_ids
  }
  out$checkpoint_matching <- selected
  out$checkpoint_radius <- radius_used
  out
}

# Purpose: recruit the complete shared initial sequence, then screen/review/lock.
# Inputs: shared baselines, support plan and its exact complete initial labels.
# Output: common implementation shape; operational ESS is NA (not performed),
# while ess_lock records information at end-of-enrollment EC lock. No top-up.
aim1_implement_planning_only <- function(data, support_plan, initial_labels, config,
                                         audit = NULL) {
  history <- prototype_baseline_view(data$historical, config)
  candidates <- prototype_baseline_view(data$trial_candidates, config)
  n_cc_plan <- support_plan$n_cc_plan
  .validate_design_recruitment_inputs(config$M, n_cc_plan, config$kappa, config$n_cc_cap)
  .validate_design_assignments(initial_labels)
  if (length(initial_labels) != config$M + n_cc_plan ||
      sum(initial_labels == "E") != config$M || sum(initial_labels == "CC") != n_cc_plan ||
      nrow(candidates) < length(initial_labels) || any(candidates$id %in% history$id)) {
    stop("Planning-only needs the unchanged complete initial quota sequence and distinct baselines.",
      call. = FALSE)
  }
  trial <- candidates[seq_along(initial_labels), , drop = FALSE]
  trial$arm <- initial_labels
  audit_event(audit, "planning_only_recruitment", "enrollment_completed",
    list(n_e = config$M, n_cc = n_cc_plan, labels = initial_labels,
      ids = trial$id, reassessment_performed = FALSE, outcomes_available = FALSE))
  screened <- history[FALSE, , drop = FALSE]
  fit <- weights <- balance <- review <- NULL
  radius <- NA_real_
  screening_available <- FALSE
  locked <- tryCatch({
    if (nrow(history)) {
      fit <- fit_prototype_source(trial, history, config, "planning_only_lock", audit)
      z_trial <- prototype_source_scores(fit, trial)$logit
      z_history <- prototype_source_scores(fit, history)$logit
      radius <- prototype_support_radius(z_trial, z_history, "planning_only_lock")
      index <- prototype_support_indices(z_trial, z_history, radius, "planning_only_lock")
      screened <- history[index, , drop = FALSE]
    }
    screening_available <- TRUE
    audit_event(audit, "planning_only_lock", "ec_screened",
      list(ids = screened$id, radius = radius, n_e = config$M, n_cc = n_cc_plan,
        outcome_information_used = FALSE))
    review <- .resolve_operational_ec_review(screened, list(
      eligible = TRUE, reason = "synthetic_sources_harmonized_by_DGP",
      provenance = "Aim1_simulation_DGP_assumption_not_clinical_review",
      reviewed_ids = screened$id, review_stage = "operational", outcome_blind = TRUE), audit)
    if (!review$eligible) {
      list(ess = 0, eligible = FALSE,
        status = if (!nrow(history)) "empty_history" else "empty_pool", reason = review$reason)
    } else {
      weights <- source_odds_weights(fit, screened, config, "planning_only_lock", audit)
      balance <- prototype_balance(trial, screened, weights$weights, config)
      list(ess = weights$ess, eligible = TRUE, status = "available", reason = NULL)
    }
  }, tsah_numerical_failure = function(e) {
    list(ess = NA_real_, eligible = FALSE, status = "numerical_fallback",
      reason = conditionMessage(e))
  })
  audit_event(audit, "planning_only_lock", "ec_locked", c(
    list(ids = screened$id, n_e = config$M, n_cc = n_cc_plan,
      outcome_information_used = FALSE, screening_available = screening_available), locked))
  operation <- list(n_e = NA_integer_, n_cc = NA_integer_, ess = NA_real_,
    ess_lock = locked$ess, ec_credit = NA_real_, n_cc_req = NA_integer_,
    n_cc_final = n_cc_plan, status = "not_applicable_no_reassessment",
    lock_status = locked$status, reason = locked$reason, ec_eligible = locked$eligible,
    screened_ids = screened$id, screening_available = screening_available,
    fit = fit, weights = weights, balance = balance, review_record = review,
    lock_n_e = config$M, lock_n_cc = n_cc_plan)
  list(trial = trial, locked_ec = screened, ec_eligible = locked$eligible,
    ess_lock = locked$ess, lock_status = locked$status,
    lock_reason = locked$reason,
    lock_ec_credit = if (is.na(locked$ess)) 0 else locked$ess,
    operation = operation,
    allocation = list(initial = initial_labels, initial_used = initial_labels,
      initial_unused = character(), resumed = character(), full = initial_labels,
      trigger_index = NA_integer_, threshold_e = NA_integer_, threshold_cc = NA_integer_))
}
