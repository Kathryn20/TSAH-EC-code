# D4-D5 common design rules. These functions do not generate patients/outcomes,
# inspect a DGP truth object, or repeat trials. The two allocation draws preserve
# the legacy prototype's named streams and sample() call order.

# Purpose: validate the fixed recruitment inputs used by the common rules.
# Inputs: positive integer targets and (when required) checkpoint/cap settings.
# Output: invisible TRUE, or an ordinary interface/configuration error.
.validate_design_recruitment_inputs <- function(M, n_cc_plan, kappa = NULL,
                                                n_cc_cap = M) {
  prototype_count(M, "M", 1L)
  prototype_count(n_cc_plan, "n_cc_plan", 1L)
  prototype_count(n_cc_cap, "n_cc_cap", 1L)
  if (n_cc_plan > M || n_cc_cap < n_cc_plan) {
    stop("Require n_cc_plan <= M and n_cc_cap >= n_cc_plan.", call. = FALSE)
  }
  if (!is.null(kappa) && (!is.numeric(kappa) || length(kappa) != 1L ||
      !is.finite(kappa) || kappa <= 0 || kappa >= 1)) {
    stop("kappa must be a finite scalar in (0, 1).", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: enforce a character E/CC assignment sequence without reading data.
# Input: possibly empty assignments; output: invisible TRUE or an ordinary error.
.validate_design_assignments <- function(assignments) {
  if (!is.character(assignments) || anyNA(assignments) ||
      any(!assignments %in% c("E", "CC"))) {
    stop("assignments must contain only character E/CC labels.", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: generate the initial concealed quota allocation, independent of DGP.
# Inputs: fixed M and initial CC target, and one named RNG stream.
# Output: a uniform random ordering of exactly M E and n_cc_plan CC labels.
# The returned sequence is an internal design object, not a staff-facing view.
design_initial_allocation <- function(M, n_cc_plan, stream) {
  .validate_design_recruitment_inputs(M, n_cc_plan)
  with_prototype_rng(stream,
    sample(c(rep("E", M), rep("CC", n_cc_plan)), replace = FALSE))
}

# Purpose: locate the FIRST position satisfying both arm-specific thresholds.
# Inputs: an observed or planned E/CC sequence, fixed targets and kappa.
# Output: the first simultaneous checkpoint index, or NA_integer_ if not met.
# This pure trigger calculation does not certify a complete recruitment phase;
# design_recruitment_state() separately enforces current quotas and the cap.
design_checkpoint_index <- function(assignments, M, n_cc_plan, kappa) {
  if (is.null(kappa)) stop("kappa must be a finite scalar in (0, 1).", call. = FALSE)
  .validate_design_recruitment_inputs(M, n_cc_plan, kappa)
  .validate_design_assignments(assignments)
  e <- cumsum(assignments == "E")
  cc <- cumsum(assignments == "CC")
  hits <- which(e >= ceiling(kappa * M) & cc >= ceiling(kappa * n_cc_plan))
  if (length(hits)) as.integer(hits[1L]) else NA_integer_
}

# Purpose: describe current recruitment state without any candidate patients.
# Inputs: assignments already made, immutable M/initial CC target/kappa, current
# CC target and cap. Use the initial CC target until reassessment is complete.
# Output: counts, thresholds, trigger position and a copy of the assignments.
# It does not advance recruitment, inspect covariates, or create an EC lock.
design_recruitment_state <- function(assignments, M, n_cc_plan, kappa,
                                      n_cc_target = n_cc_plan,
                                      n_cc_cap = M) {
  .validate_design_recruitment_inputs(M, n_cc_plan, kappa, n_cc_cap)
  .validate_design_assignments(assignments)
  prototype_count(n_cc_target, "n_cc_target", n_cc_plan)
  n_e <- as.integer(sum(assignments == "E"))
  n_cc <- as.integer(sum(assignments == "CC"))
  if (n_cc_target > n_cc_cap || n_e > M || n_cc > n_cc_target) {
    stop("Current enrollment/target exceeds a fixed recruitment quota or cap.",
         call. = FALSE)
  }
  trigger <- design_checkpoint_index(assignments, M, n_cc_plan, kappa)
  structure(list(M = M, n_cc_plan = n_cc_plan, kappa = kappa,
                 n_cc_target = n_cc_target, n_cc_cap = n_cc_cap,
                 n_e = n_e, n_cc = n_cc, n_total = length(assignments),
                 threshold_e = as.integer(ceiling(kappa * M)),
                 threshold_cc = as.integer(ceiling(kappa * n_cc_plan)),
                 checkpoint_index = trigger,
                 checkpoint_reached = !is.na(trigger),
                 assignments = assignments),
            class = c("tsah_recruitment_state", "list"))
}

# Purpose: verify a recruitment-state snapshot against its assignment history.
# Input: a state from design_recruitment_state(); output: its checked canonical
# copy. Corrupted counts are ordinary interface errors, not clinical decisions.
.validate_design_recruitment_state <- function(state) {
  needed <- c("M", "n_cc_plan", "kappa", "n_cc_cap", "n_cc_target",
              "n_e", "n_cc", "n_total", "assignments")
  if (!inherits(state, "tsah_recruitment_state") ||
      !all(needed %in% names(state))) {
    stop("Supply a recruitment-state snapshot from design_recruitment_state().",
         call. = FALSE)
  }
  checked <- design_recruitment_state(state$assignments, state$M,
    state$n_cc_plan, state$kappa, state$n_cc_target, state$n_cc_cap)
  if (!identical(state$n_e, checked$n_e) ||
      !identical(state$n_cc, checked$n_cc) ||
      !identical(state$n_total, checked$n_total)) {
    stop("Recruitment-state counts disagree with recorded assignments.", call. = FALSE)
  }
  checked
}

# Purpose: consume one internal allocation label without generating a patient.
# Inputs: current state, the exact remaining concealed queue, and an explicit
# assertion that the operational reassessment/lock decision has been completed.
# Output: one assignment (or NA when paused/completed), updated state/queue and
# status. Reaching the first checkpoint pauses subsequent enrollment; this pure
# rule draws no random numbers and never exposes a future label as an assignment.
# pending_labels is internal application state, not an enrolling-staff view.
design_next_assignment <- function(state, pending_labels,
                                     reassessment_complete = FALSE) {
  checked <- .validate_design_recruitment_state(state)
  .validate_design_assignments(pending_labels)
  if (!is.logical(reassessment_complete) || length(reassessment_complete) != 1L ||
      is.na(reassessment_complete)) {
    stop("reassessment_complete must be one nonmissing logical value.", call. = FALSE)
  }
  if (sum(pending_labels == "E") != checked$M - checked$n_e ||
      sum(pending_labels == "CC") != checked$n_cc_target - checked$n_cc) {
    stop("Pending allocation queue does not match the exact remaining quotas.",
         call. = FALSE)
  }
  if (reassessment_complete && !checked$checkpoint_reached) {
    stop("Reassessment cannot be completed before its checkpoint.", call. = FALSE)
  }
  if (!reassessment_complete && checked$checkpoint_reached) {
    if (checked$checkpoint_index != checked$n_total) {
      stop("Recruitment advanced beyond the first checkpoint without reassessment.",
           call. = FALSE)
    }
    return(list(assignment = NA_character_, pending_labels = pending_labels,
                state = checked, status = "awaiting_reassessment", paused = TRUE,
                enrollment_complete = FALSE))
  }
  if (!length(pending_labels)) {
    return(list(assignment = NA_character_, pending_labels = character(),
                state = checked, status = "completed", paused = FALSE,
                enrollment_complete = TRUE))
  }
  assignment <- pending_labels[1L]
  remainder <- if (length(pending_labels) > 1L) pending_labels[-1L] else character()
  updated <- design_recruitment_state(c(checked$assignments, assignment),
    checked$M, checked$n_cc_plan, checked$kappa,
    n_cc_target = checked$n_cc_target, n_cc_cap = checked$n_cc_cap)
  paused <- !reassessment_complete && updated$checkpoint_reached
  completed <- !paused && !length(remainder)
  list(assignment = unname(assignment), pending_labels = remainder,
       state = updated,
       status = if (paused) "checkpoint_reached" else if (completed) "completed" else "assigned",
       paused = paused, enrollment_complete = completed)
}

# Purpose: allocate exactly the remaining places after the final CC decision.
# Inputs: a pre-lock recruitment-state snapshot, final CC target and the separate
# remaining-allocation stream. No patients, outcomes, or EC data are generated.
# Output: remaining counts/labels, combined assignments, state_at_resume and
# completed state. Previous assignments, M and initial CC commitment are fixed.
design_remaining_allocation <- function(state, n_cc_final, stream) {
  state <- .validate_design_recruitment_state(state)
  if (!state$checkpoint_reached || state$checkpoint_index != state$n_total) {
    stop("Remaining allocation requires the first-checkpoint state.", call. = FALSE)
  }
  prototype_count(n_cc_final, "n_cc_final", 1L)
  if (n_cc_final < max(state$n_cc, state$n_cc_plan, state$n_cc_target) ||
      n_cc_final > state$n_cc_cap) {
    stop("Final CC target would reduce a commitment or exceed its cap.", call. = FALSE)
  }
  remaining_e <- as.integer(state$M - state$n_e)
  remaining_cc <- as.integer(n_cc_final - state$n_cc)
  labels <- with_prototype_rng(stream, {
    places <- c(rep("E", remaining_e), rep("CC", remaining_cc))
    if (length(places)) sample(places, replace = FALSE) else character()
  })
  assignments <- c(state$assignments, labels)
  at_resume <- design_recruitment_state(state$assignments, state$M,
    state$n_cc_plan, state$kappa, n_cc_target = n_cc_final,
    n_cc_cap = state$n_cc_cap)
  completed <- design_recruitment_state(assignments, state$M, state$n_cc_plan,
    state$kappa, n_cc_target = n_cc_final, n_cc_cap = state$n_cc_cap)
  list(remaining_e = remaining_e, remaining_cc = remaining_cc,
       n_cc_final = as.integer(n_cc_final), labels = labels,
       assignments = assignments, state_at_resume = at_resume, state = completed)
}

# Purpose: require an explicit outcome-blind operational usability decision.
# Inputs: screened baseline-only pool and a record, or an explicit provider
# function taking that pool and returning eligible/reason/provenance/reviewed_ids.
# Output: validated declaration, never an automatic clinical approval. Empty
# pools bypass review; software/provider errors remain ordinary errors.
.resolve_operational_ec_review <- function(screened, review_record,
                                            audit = NULL,
                                            reject_for_test = FALSE) {
  if (!nrow(screened)) {
    out <- list(eligible = FALSE, reason = "empty_screened_pool",
                provenance = "no_nonempty_pool_to_review",
                reviewed_ids = character(), review_stage = "operational",
                outcome_blind = TRUE, record_supplied = FALSE,
                status = "not_required", clinical_review_verified = FALSE)
  } else {
    if (is.null(review_record)) {
      audit_event(audit, "operational", "ec_review_missing",
                  list(screened_ids = screened$id, evidence_class = "C"))
      stop("An explicit operational review_record is required for a nonempty EC pool.",
           call. = FALSE)
    }
    if (is.function(review_record)) {
      review_record <- tryCatch(review_record(screened), error = function(e) {
        stop(structure(list(message = paste("Operational review provider failed:",
          conditionMessage(e)), call = NULL, parent = e),
          class = c("tsah_review_provider_error", "error", "condition")))
      })
    }
    required <- c("eligible", "reason", "provenance", "reviewed_ids",
                  "review_stage", "outcome_blind")
    if (!is.list(review_record) || is.null(names(review_record)) ||
        anyNA(names(review_record)) || any(!nzchar(names(review_record))) ||
        anyDuplicated(names(review_record)) ||
        !all(required %in% names(review_record))) {
      stop("review_record needs unique named eligibility/reason/provenance/IDs/stage/blinding fields.",
           call. = FALSE)
    }
    eligible <- review_record[["eligible"]]
    if (!is.logical(eligible) || length(eligible) != 1L || is.na(eligible)) {
      stop("review_record$eligible must be one nonmissing logical value.", call. = FALSE)
    }
    for (field in c("reason", "provenance")) {
      value <- review_record[[field]]
      if (!is.character(value) || length(value) != 1L || is.na(value) ||
          !nzchar(trimws(value))) {
        stop("review_record$", field, " must be a nonempty string.", call. = FALSE)
      }
    }
    ids <- review_record[["reviewed_ids"]]
    if (!is.character(ids) || anyNA(ids) || any(!nzchar(ids)) ||
        anyDuplicated(ids) || !setequal(ids, screened$id)) {
      stop("review_record$reviewed_ids must identify exactly the screened EC pool.",
           call. = FALSE)
    }
    phase <- review_record[["review_stage"]]
    if (!is.character(phase) || length(phase) != 1L ||
        is.na(phase) || phase != "operational") {
      stop("An operational review cannot reuse a different-stage review record.",
           call. = FALSE)
    }
    blind <- review_record[["outcome_blind"]]
    if (!is.logical(blind) || length(blind) != 1L ||
        is.na(blind) || !blind) {
      stop("Operational EC review must be outcome-blind.", call. = FALSE)
    }
    out <- review_record
    out$review_stage <- "operational"
    out$record_supplied <- TRUE
    out$clinical_review_verified <- FALSE
    out$status <- "recorded_declaration"
    # A review record is supplied evidence metadata; this numerical module does
    # not validate its clinical criteria or invent an approval threshold.
    out$evidence_class <- "C"
  }
  if (reject_for_test && nrow(screened)) {
    out$eligible <- FALSE
    out$reason <- "test_injected_usability_rejection"
  }
  audit_event(audit, "operational", "ec_usability_review",
              list(screened_ids = screened$id, eligible = out$eligible,
                   reason = out$reason, outcome_information_used = FALSE,
                   provenance = out$provenance, review_record = out))
  out
}

# Purpose: perform the operational reassessment, review, EC lock and CC top-up.
# Inputs: accrued E+CC baseline rows/arm labels AT the first checkpoint,
# historical baseline candidates, initial CC commitment, fixed design config,
# explicit operational review (record/provider), audit and test-only faults.
# Output: immutable locked_ec membership, separate ec_eligible flag, operational
# ESS/credit/status, final CC target, remaining quotas and the review record.
# M/previous assignments/initial CC commitment never change. Only expected
# numerical fitting/weight failures trigger the recruitment fallback; invalid
# inputs, missing reviews and software errors are not statistical outcomes.
reassess_lock_topup <- function(accrued, historical, n_cc_plan, config,
                                 audit = NULL, faults = list(),
                                 review_record = NULL) {
  .validate_design_recruitment_inputs(config$M, n_cc_plan, config$kappa,
                                       config$n_cc_cap)
  if (!is.numeric(config$rho_min) || length(config$rho_min) != 1L ||
      !is.finite(config$rho_min) || config$rho_min <= 0 || config$rho_min > 1 ||
      n_cc_plan < ceiling(config$rho_min * config$M)) {
    stop("Initial CC commitment must satisfy the fixed randomized-control floor.",
         call. = FALSE)
  }
  if (!is.data.frame(accrued) || !"arm" %in% names(accrued)) {
    stop("Accrued baselines require recorded E/CC arm labels.", call. = FALSE)
  }
  assignments <- accrued$arm
  state <- design_recruitment_state(assignments, config$M, n_cc_plan,
    config$kappa, n_cc_cap = config$n_cc_cap)
  if (!state$checkpoint_reached || state$checkpoint_index != state$n_total) {
    stop("Reassessment must use the first simultaneous checkpoint cohort.",
         call. = FALSE)
  }
  accrued <- prototype_baseline_view(accrued, config)
  accrued$arm <- assignments
  historical <- prototype_baseline_view(historical, config)
  if (any(accrued$id %in% historical$id)) {
    stop("Accrued randomized and historical patients must have distinct IDs.",
         call. = FALSE)
  }
  fit <- NULL
  screened <- historical[FALSE, , drop = FALSE]
  screening_available <- FALSE
  weights <- NULL
  balance <- NULL
  review <- NULL
  if (!nrow(historical)) {
    op <- list(ess = 0, ec_credit = 0, eligible = FALSE,
               status = "empty_history", reason = "no_historical_candidates")
    screening_available <- TRUE
  } else {
    op <- tryCatch({
      fit <- fit_prototype_source(accrued, historical, config, "operational",
                                  audit = audit, faults = faults[["operational"]])
      z_trial <- prototype_source_scores(fit, accrued)$logit
      z_history <- prototype_source_scores(fit, historical)$logit
      radius <- prototype_support_radius(z_trial, z_history, "operational")
      index <- prototype_support_indices(z_trial, z_history, radius,
                                          "operational")
      screened <- historical[index, , drop = FALSE]
      screening_available <- TRUE
      audit_event(audit, "operational", "ec_screened",
                  list(screened_ids = screened$id, radius = radius,
                       n_ec_unique = nrow(screened), outcome_information_used = FALSE))
      review <- .resolve_operational_ec_review(screened, review_record, audit,
        reject_for_test = prototype_fault(faults, "operational_review"))
      if (!review$eligible) {
        list(ess = 0, ec_credit = 0, eligible = FALSE,
             status = if (nrow(screened)) "review_rejected" else "empty_pool",
             reason = review$reason)
      } else {
        if (prototype_fault(faults, "operational_weights")) {
          audit_event(audit, "operational", "test_fault_injected",
                      list(target = "operational_weights"))
          stop_prototype_numerical("operational", "injected_weight_failure")
        }
        weights <- source_odds_weights(fit, screened, config, "operational",
                                        audit = audit)
        balance <- prototype_balance(accrued, screened, weights$weights, config)
        list(ess = weights$ess, ec_credit = weights$ess, eligible = TRUE,
             status = "available", reason = NULL)
      }
    }, tsah_numerical_failure = function(e) {
      audit_event(audit, "operational", "numerical_fallback",
                  list(reason = conditionMessage(e), ess = NA_real_, ec_credit = 0,
                       screened_ids = screened$id,
                       screening_available = screening_available,
                       ec_locked_out = TRUE))
      list(ess = NA_real_, ec_credit = 0, eligible = FALSE,
           status = "numerical_fallback", reason = conditionMessage(e))
    })
  }
  n_cc_req <- prototype_cc_requirement(config$M, config$rho_min, op$ec_credit)
  n_cc_final <- as.integer(min(config$n_cc_cap,
                               max(state$n_cc, n_cc_plan, n_cc_req)))
  remaining_e <- as.integer(config$M - state$n_e)
  remaining_cc <- as.integer(n_cc_final - state$n_cc)
  if (remaining_e < 0L || remaining_cc < 0L || n_cc_final < n_cc_plan) {
    stop("Operational target would reduce prior enrollment/commitment.", call. = FALSE)
  }
  locked <- screened
  audit_event(audit, "operational", "ec_locked",
              list(ids = locked$id, eligible = op$eligible, status = op$status,
                   reason = op$reason, screening_available = screening_available,
                   outcome_information_used = FALSE))
  audit_event(audit, "operational", "cc_target_confirmed",
              list(n_cc_plan = n_cc_plan, n_cc_op = state$n_cc, n_cc_req = n_cc_req,
                   n_cc_final = n_cc_final, ess = op$ess, ec_credit = op$ec_credit,
                   remaining_e = remaining_e, remaining_cc = remaining_cc))
  operation <- list(n_e = state$n_e, n_cc = state$n_cc, ess = op$ess,
                    ec_credit = op$ec_credit, n_cc_req = n_cc_req,
                    n_cc_final = n_cc_final, screened_ids = screened$id,
                    screening_available = screening_available, fit = fit,
                    weights = weights, balance = balance, status = op$status,
                    reason = op$reason, ec_eligible = op$eligible,
                    review_record = review)
  list(locked_ec = locked, ec_eligible = op$eligible, operation = operation,
       remaining_e = remaining_e, remaining_cc = remaining_cc,
       state_at_lock = state)
}
