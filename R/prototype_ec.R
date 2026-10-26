# Fixed-input EC planning and Stage 2 conduct (debug prototype).
# Purpose/input/output contracts are in docs/FIXED_INPUT_PROTOTYPE_SPEC.md.
# These functions operate on baseline covariates and counts only. Y columns,
# if supplied by a caller, are removed before any fit or operational decision.

# Purpose: enforce a baseline-only module boundary.
# Input: a validated patient frame/config; output: id plus the six covariates.
prototype_baseline_view <- function(data, config) {
  validate_prototype_baselines(data, config)
  data[, c("id", config$covariates), drop = FALSE]
}

# Purpose: calculate the support radius from within-group logit-score SDs.
# Input: fitted logit scores in the current trial proxy and historical source.
# Output: one finite nonnegative radius; no outcome information is involved.
prototype_support_radius <- function(z_trial, z_historical, stage) {
  if (!is.numeric(z_trial) || !is.numeric(z_historical) ||
      length(z_trial) < 1L || length(z_historical) < 1L ||
      any(!is.finite(c(z_trial, z_historical)))) {
    stop_prototype_numerical(stage, "unavailable_support_scores")
  }
  denominator <- length(z_trial) + length(z_historical) - 2L
  if (denominator <= 0L) {
    stop_prototype_numerical(stage, "insufficient_support_score_variance")
  }
  # A singleton group's centered sum of squares is zero; this avoids 0*NA.
  ss_trial <- sum((z_trial - mean(z_trial))^2)
  ss_historical <- sum((z_historical - mean(z_historical))^2)
  radius <- 0.2 * sqrt((ss_trial + ss_historical) / denominator)
  if (!is.finite(radius) || radius < 0) {
    stop_prototype_numerical(stage, "unavailable_support_radius")
  }
  radius
}

# Purpose: perform the manuscript's range-plus-radius support screening.
# Input: reference logit scores, historical logit scores, and a fixed radius.
# Output: historical row indices, retained in original order and without a
# cap at M. Unique patient validation belongs to the baseline pool boundary.
prototype_support_indices <- function(reference, historical, radius,
                                      stage = "support_screening") {
  if (!is.numeric(reference) || !length(reference) ||
      !is.numeric(historical) || any(!is.finite(c(reference, historical))) ||
      length(radius) != 1L || !is.finite(radius) || radius < 0) {
    stop_prototype_numerical(stage, "unavailable_support_screening")
  }
  if (!length(historical)) return(integer())
  lower <- min(reference)
  upper <- max(reference)
  close <- vapply(historical, function(z) min(abs(z - reference)) <= radius,
                  logical(1))
  which(historical >= lower & historical <= upper & close)
}

# Purpose: translate credited EC information to the minimum CC requirement.
# Input: target M, randomized-control floor and finite credited ESS.
# Output: the integer target max(ceil(rho_min*M), ceil(M-credit)).
prototype_cc_requirement <- function(M, rho_min, ec_credit) {
  if (length(ec_credit) != 1L || !is.finite(ec_credit) || ec_credit < 0) {
    stop("EC recruitment credit must be one finite nonnegative number.",
         call. = FALSE)
  }
  as.integer(max(ceiling(rho_min * M), ceiling(M - ec_credit)))
}

# Purpose: summarize all requested valid predictive draws.
# Input: a draw table including genuine empty pools with ESS=0.
# Output: the prespecified ESS quantile; unavailable draws raise a numerical
# failure rather than being discarded or relabelled as empty.
prototype_summarize_ess <- function(draws, config) {
  if (!is.data.frame(draws) || !all(c("ess", "available") %in% names(draws)) ||
      nrow(draws) != config$B) {
    stop("Predictive draw table does not match the requested B.", call. = FALSE)
  }
  if (anyNA(draws$available) || any(!draws$available) ||
      any(!is.finite(draws$ess)) || any(draws$ess < 0)) {
    stop_prototype_numerical("planning", "unavailable_predictive_ess")
  }
  as.numeric(stats::quantile(draws$ess, probs = config$xi,
                             type = config$quantile_type, names = FALSE))
}

# Purpose: forecast usable weighted EC information before Stage 2 recruitment.
# Input: Stage 1 and historical baselines, fixed M/config, predictive RNG stream.
# Output: all predictive records, planning ESS/credit, and initial CC target.
plan_ec_information <- function(stage1, historical, config, stream,
                                audit = NULL, faults = list()) {
  stage1 <- prototype_baseline_view(stage1, config)
  historical <- prototype_baseline_view(historical, config)
  if (nrow(stage1) != config$n_S) {
    stop("Stage 1 baseline count differs from n_S.", call. = FALSE)
  }
  fit <- NULL
  draws <- data.frame(draw_id = seq_len(config$B),
                      n_ec_unique = rep(NA_integer_, config$B),
                      ess = rep(NA_real_, config$B),
                      available = rep(FALSE, config$B),
                      state = rep("not_generated", config$B),
                      mu = rep(NA_real_, config$B),
                      sigma2 = rep(NA_real_, config$B),
                      lower = rep(NA_real_, config$B),
                      upper = rep(NA_real_, config$B),
                      radius = rep(NA_real_, config$B),
                      reason = rep(NA_character_, config$B),
                      stringsAsFactors = FALSE)
  draw_ids <- rep(list(character()), config$B)
  if (!nrow(historical)) {
    audit_event(audit, "planning", "empty_history",
                list(planning_ess = 0, ec_credit = 0,
                     n_cc_plan = config$M, predictive_draws_generated = 0L))
    return(list(planning_ess = 0, ec_credit = 0, n_cc_plan = config$M,
                status = "empty_history", reason = "no_historical_candidates",
                fit = NULL, draws = draws[FALSE, , drop = FALSE],
                draw_ids = list(), reference_size = config$M))
  }
  tryCatch({
    fit <- fit_prototype_source(stage1, historical, config, "planning",
                                audit = audit, faults = faults[["planning"]])
    z_trial <- prototype_source_scores(fit, stage1)$logit
    z_history <- prototype_source_scores(fit, historical)$logit
    s2 <- stats::var(z_trial)
    if (length(z_trial) < 2L || !is.finite(s2) || s2 <= 0) {
      stop_prototype_numerical("planning", "unavailable_stage1_score_variance")
    }
    radius <- prototype_support_radius(z_trial, z_history, "planning")
    if (prototype_fault(faults, "planning_prediction")) {
      audit_event(audit, "planning", "test_fault_injected",
                  list(target = "planning_prediction"))
      stop_prototype_numerical("planning", "injected_prediction_failure")
    }
    with_prototype_rng(stream, {
      for (b in seq_len(config$B)) {
        mu <- sigma2 <- NA_real_
        reference <- numeric()
        index <- integer()
        ids <- character()
        selection_available <- FALSE
        one <- tryCatch({
          sigma2 <- (length(z_trial) - 1) * s2 /
            stats::rchisq(1L, df = length(z_trial) - 1L)
          mu <- stats::rnorm(1L, mean(z_trial), sqrt(sigma2 / length(z_trial)))
          reference <- stats::rnorm(config$M, mu, sqrt(sigma2))
          if (!is.finite(sigma2) || sigma2 <= 0 || !is.finite(mu) ||
              any(!is.finite(reference))) {
            stop_prototype_numerical("planning", "unavailable_predictive_scores")
          }
          index <- prototype_support_indices(reference, z_history, radius,
                                              "planning")
          ids <- historical$id[index]
          selection_available <- TRUE
          if (!length(index)) {
            info <- list(ess = 0)
          } else {
            if (prototype_fault(faults, "planning_weights")) {
              audit_event(audit, "planning", "test_fault_injected",
                          list(target = "planning_weights", draw_id = b))
              stop_prototype_numerical("planning", "injected_weight_failure")
            }
            info <- source_odds_weights(fit, historical[index, , drop = FALSE],
                                        config, "planning", audit = audit)
          }
          list(index = index, ids = ids, selection_available = TRUE,
               ess = info$ess, available = TRUE,
               state = if (length(index)) "weighted_pool" else "empty_pool",
               mu = mu, sigma2 = sigma2, lower = min(reference),
               upper = max(reference), reason = NA_character_)
        }, tsah_numerical_failure = function(e) {
          list(index = index, ids = ids, selection_available = selection_available,
               ess = NA_real_, available = FALSE, state = "unavailable",
               mu = mu, sigma2 = sigma2,
               lower = if (length(reference) && all(is.finite(reference))) min(reference) else NA_real_,
               upper = if (length(reference) && all(is.finite(reference))) max(reference) else NA_real_,
               reason = conditionMessage(e))
        })
        draws[b, c("n_ec_unique", "ess", "available", "state", "mu",
                   "sigma2", "lower", "upper", "radius", "reason")] <-
          list(if (one$selection_available) length(one$ids) else NA_integer_, one$ess,
               one$available, one$state, one$mu, one$sigma2, one$lower,
               one$upper, radius, one$reason)
        draw_ids[[b]] <- one$ids
        audit_event(audit, "planning", "predictive_draw",
                    list(draw_id = b, state = one$state, ess = one$ess,
                         n_ec_unique = draws$n_ec_unique[b],
                         reason = one$reason))
      }
    })
    ess <- prototype_summarize_ess(draws, config)
    n_cc <- prototype_cc_requirement(config$M, config$rho_min, ess)
    audit_event(audit, "planning", "plan_completed",
                list(planning_ess = ess, ec_credit = ess, n_cc_plan = n_cc,
                     predictive_draws_requested = config$B,
                     predictive_draws_generated = sum(draws$state != "not_generated")))
    list(planning_ess = ess, ec_credit = ess, n_cc_plan = n_cc,
         status = "available", reason = NULL, fit = fit, draws = draws,
         draw_ids = draw_ids, reference_size = config$M,
         score_radius = radius)
  }, tsah_numerical_failure = function(e) {
    audit_event(audit, "planning", "numerical_fallback",
                list(reason = conditionMessage(e), planning_ess = NA_real_,
                     ec_credit = 0, n_cc_plan = config$M,
                     predictive_draws_requested = config$B,
                     predictive_draws_generated = sum(draws$state != "not_generated")))
    list(planning_ess = NA_real_, ec_credit = 0, n_cc_plan = config$M,
         status = "numerical_fallback", reason = conditionMessage(e),
         fit = fit, draws = draws, draw_ids = draw_ids,
         reference_size = config$M)
  })
}

# Purpose: apply synthetic-data provenance/harmonization review before EC credit.
# Input: screened baseline IDs and an explicit test-only review rejection flag.
# Output: eligibility and a recorded reason; covariate balance is descriptive.
prototype_ec_review <- function(screened, stage, audit = NULL,
                                reject_for_test = FALSE) {
  passed <- nrow(screened) > 0L && !reject_for_test
  reason <- if (!nrow(screened)) "empty_screened_pool" else if (reject_for_test) {
    "test_injected_usability_rejection"
  } else "synthetic_sources_harmonized_by_DGP"
  audit_event(audit, stage, "ec_usability_review",
              list(screened_ids = screened$id, eligible = passed, reason = reason,
                   outcome_information_used = FALSE))
  list(eligible = passed, reason = reason)
}

# Purpose: conduct one Stage 2 trajectory without outcome access.
# Input: baseline-only data, initial CC commitment, fixed operational rules/streams.
# Output: randomized baseline cohort, immutable locked EC set, counts, allocations
# and reasons. Source/weight failures change recruitment credit, not missingness.
implement_stage2 <- function(data, plan, config, streams, audit = NULL,
                            faults = list()) {
  if (!is.list(data) || !all(c("historical", "trial_candidates") %in% names(data))) {
    stop("Stage 2 implementation needs historical and trial candidate baselines.",
         call. = FALSE)
  }
  historical <- prototype_baseline_view(data$historical, config)
  candidates <- prototype_baseline_view(data$trial_candidates, config)
  n_cc_plan <- plan$n_cc_plan
  if (length(n_cc_plan) != 1L || !is.numeric(n_cc_plan) ||
      !is.finite(n_cc_plan) || n_cc_plan != floor(n_cc_plan) || n_cc_plan < 1 ||
      n_cc_plan > config$n_cc_cap || config$n_cc_cap < 1 ||
      nrow(candidates) < config$M + config$n_cc_cap) {
    stop("Initial CC target/cap or candidate baseline stream is invalid.",
         call. = FALSE)
  }
  initial <- with_prototype_rng(streams$allocation_initial,
    sample(c(rep("E", config$M), rep("CC", n_cc_plan)), replace = FALSE))
  threshold_e <- as.integer(ceiling(config$kappa * config$M))
  threshold_cc <- as.integer(ceiling(config$kappa * n_cc_plan))
  cumulative_e <- cumsum(initial == "E")
  cumulative_cc <- cumsum(initial == "CC")
  hits <- which(cumulative_e >= threshold_e & cumulative_cc >= threshold_cc)
  if (!length(hits)) stop("No valid operational trigger in initial quotas.", call. = FALSE)
  trigger <- hits[1L]
  used <- initial[seq_len(trigger)]
  accrued <- candidates[seq_len(trigger), , drop = FALSE]
  accrued$arm <- used
  n_e_op <- as.integer(sum(used == "E"))
  n_cc_op <- as.integer(sum(used == "CC"))
  audit_event(audit, "implementation", "initial_allocation_created",
              list(n_e_target = config$M, n_cc_plan = n_cc_plan,
                   labels = initial, allocation_visibility = "internal_audit_only"))
  audit_event(audit, "operational", "trigger_reached",
              list(trigger_index = trigger, threshold_e = threshold_e,
                   threshold_cc = threshold_cc, n_e = n_e_op, n_cc = n_cc_op,
                   ids = accrued$id, outcome_information_used = FALSE))
  fit <- NULL
  screened <- historical[FALSE, , drop = FALSE]
  screening_available <- FALSE
  weights <- NULL
  balance <- NULL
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
      review <- prototype_ec_review(screened, "operational", audit,
                                     prototype_fault(faults, "operational_review"))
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
                               max(n_cc_op, n_cc_plan, n_cc_req)))
  remain_e <- as.integer(config$M - n_e_op)
  remain_cc <- as.integer(n_cc_final - n_cc_op)
  if (remain_e < 0L || remain_cc < 0L || n_cc_final < n_cc_plan) {
    stop("Operational target would reduce prior enrollment/commitment.", call. = FALSE)
  }
  # Membership is locked before recruitment resumes, including a rejected pool
  # whose IDs must remain in the audit rather than silently disappearing.
  locked <- screened
  audit_event(audit, "operational", "ec_locked",
              list(ids = locked$id, eligible = op$eligible, status = op$status,
                   reason = op$reason, screening_available = screening_available,
                   outcome_information_used = FALSE))
  audit_event(audit, "operational", "cc_target_confirmed",
              list(n_cc_plan = n_cc_plan, n_cc_op = n_cc_op, n_cc_req = n_cc_req,
                   n_cc_final = n_cc_final, ess = op$ess, ec_credit = op$ec_credit,
                   remaining_e = remain_e, remaining_cc = remain_cc))
  remaining <- with_prototype_rng(streams$allocation_remaining, {
    labels <- c(rep("E", remain_e), rep("CC", remain_cc))
    if (length(labels)) sample(labels, replace = FALSE) else character()
  })
  final_labels <- c(used, remaining)
  trial <- candidates[seq_along(final_labels), , drop = FALSE]
  trial$arm <- final_labels
  if (sum(trial$arm == "E") != config$M ||
      sum(trial$arm == "CC") != n_cc_final ||
      !identical(head(final_labels, trigger), used)) {
    stop("Final allocation does not preserve exact quotas/assignments.", call. = FALSE)
  }
  audit_event(audit, "implementation", "enrollment_completed",
              list(n_e = config$M, n_cc = n_cc_final,
                   n_randomized = nrow(trial), labels = final_labels,
                   ids = trial$id, outcomes_available = FALSE,
                   locked_ids = locked$id))
  operation <- list(n_e = n_e_op, n_cc = n_cc_op, ess = op$ess,
                    ec_credit = op$ec_credit, n_cc_req = n_cc_req,
                    n_cc_final = n_cc_final, screened_ids = screened$id,
                    screening_available = screening_available, fit = fit,
                    weights = weights, balance = balance, status = op$status,
                    reason = op$reason, ec_eligible = op$eligible)
  list(trial = trial, locked_ec = locked, ec_eligible = op$eligible,
       operation = operation,
       allocation = list(initial = initial, initial_used = used,
                         initial_unused = if (trigger < length(initial)) {
                           initial[seq.int(trigger + 1L, length(initial))]
                         } else character(),
                         resumed = remaining, full = final_labels,
                         trigger_index = trigger, threshold_e = threshold_e,
                         threshold_cc = threshold_cc))
}
