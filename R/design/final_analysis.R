# Single-replicate final analysis. No operating-characteristic claims are made.
# Stage 1 outcomes, EC selection and recruitment are never rerun here.

# Purpose: evaluate the manuscript's ESS-capped hybrid ATE formula.
# Inputs: binary E/CC outcomes and optional EC outcomes with positive weights.
# Output: response means, ESS, mixing shares and the risk-difference estimate.
mix_prototype_ate <- function(y_e, y_cc, y_ec = numeric(),
                              weights = numeric(), rho_min) {
  check_binary <- function(y, name, allow_empty = FALSE) {
    if (!is.numeric(y) || anyNA(y) || any(!is.finite(y)) ||
        any(!y %in% c(0, 1)) || (!allow_empty && !length(y))) {
      stop(name, " must contain finite binary outcomes.", call. = FALSE)
    }
  }
  check_binary(y_e, "y_e")
  check_binary(y_cc, "y_cc")
  check_binary(y_ec, "y_ec", allow_empty = TRUE)
  if (!is.numeric(rho_min) || length(rho_min) != 1L ||
      !is.finite(rho_min) || rho_min <= 0 || rho_min > 1) {
    stop("rho_min must lie in (0, 1].", call. = FALSE)
  }
  if (!is.numeric(weights) || length(weights) != length(y_ec) ||
      anyNA(weights) || any(!is.finite(weights)) || any(weights <= 0)) {
    stop("EC weights must be positive, finite, and match EC outcomes.",
         call. = FALSE)
  }
  mu_e <- mean(y_e)
  mu_cc <- mean(y_cc)
  if (length(y_ec)) {
    # Global rescaling leaves the manuscript estimator and ESS unchanged.
    # It avoids overflow without trimming observations or changing weights.
    scaled <- weights / max(weights)
    ess <- sum(scaled)^2 / sum(scaled^2)
    mu_ec <- sum(scaled * y_ec) / sum(scaled)
    omega_ec <- min(ess / (length(y_cc) + ess), 1 - rho_min)
  } else {
    ess <- 0
    mu_ec <- NA_real_
    omega_ec <- 0
  }
  mu_control <- if (omega_ec > 0) {
    (1 - omega_ec) * mu_cc + omega_ec * mu_ec
  } else mu_cc
  list(estimate = mu_e - mu_control, mu_e = mu_e, mu_cc = mu_cc,
       mu_ec = mu_ec, mu_control = mu_control, ess = ess,
       omega_ec = omega_ec, omega_cc = 1 - omega_ec,
       n_e = length(y_e), n_cc = length(y_cc), n_ec = length(y_ec))
}

prototype_empty_bootstrap <- function() {
  data.frame(branch = character(), draw = integer(), estimate = numeric(),
             valid = logical(), reason = character(), stringsAsFactors = FALSE)
}

prototype_empty_final_weights <- function() {
  data.frame(id = character(), raw_weight = numeric(), weight = numeric(),
             source_logit = numeric(), source_prob = numeric(),
             stringsAsFactors = FALSE)
}

validate_prototype_analysis_data <- function(trial, locked_ec, config) {
  validate_prototype_baselines(trial, config)
  validate_prototype_baselines(locked_ec, config)
  if (!"arm" %in% names(trial) || !is.character(trial$arm) ||
      anyNA(trial$arm) || any(!trial$arm %in% c("E", "CC"))) {
    stop("Final trial data must have character arm E/CC.", call. = FALSE)
  }
  for (nm in c("trial", "locked_ec")) {
    z <- get(nm)
    if (nrow(z) && (!"Y" %in% names(z) || !is.numeric(z$Y) ||
        anyNA(z$Y) || any(!is.finite(z$Y)) || any(!z$Y %in% c(0, 1)))) {
      stop(nm, " must have finite binary Y.", call. = FALSE)
    }
  }
  n_e <- sum(trial$arm == "E")
  n_cc <- sum(trial$arm == "CC")
  if (n_e != config$M || n_cc < ceiling(config$rho_min * config$M) ||
      n_cc > config$n_cc_cap) {
    stop("Final randomized enrollment is inconsistent with fixed targets.",
         call. = FALSE)
  }
  if (any(trial$id %in% locked_ec$id)) {
    stop("A patient ID cannot be both randomized and external.", call. = FALSE)
  }
  if (length(config$B_boot) != 1L || !is.numeric(config$B_boot) ||
      !is.finite(config$B_boot) || config$B_boot < 2 ||
      config$B_boot != floor(config$B_boot)) {
    stop("B_boot must be an integer >= 2.", call. = FALSE)
  }
  if (length(config$alpha_star) != 1L || !is.finite(config$alpha_star) ||
      config$alpha_star <= 0 || config$alpha_star >= .5) {
    stop("alpha_star must lie in (0, .5).", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: validate and retain a final-stage, outcome-blind EC usability record.
# Inputs: explicit review metadata, immutable EC IDs, operational eligibility,
# and an explicit choice whether the legacy synthetic assumption is permitted.
# Output: review decision and provenance. This helper does not inspect outcomes,
# evaluate new clinical criteria, re-screen ECs, or make recruitment decisions.
resolve_prototype_final_review <- function(final_review, locked_ids,
                                            operational_eligible,
                                            audit = NULL,
                                            require_explicit = FALSE) {
  if (!is.logical(operational_eligible) || length(operational_eligible) != 1L ||
      is.na(operational_eligible)) {
    stop("operational_eligible must be one nonmissing logical value.", call. = FALSE)
  }
  if (!is.character(locked_ids) || anyNA(locked_ids) ||
      any(!nzchar(locked_ids)) || anyDuplicated(locked_ids)) {
    stop("locked_ids must be unique, nonmissing patient IDs.", call. = FALSE)
  }
  needed <- operational_eligible && length(locked_ids) > 0L
  if (is.null(final_review)) {
    if (needed && require_explicit) {
      audit_event(audit, "final_analysis", "final_review_missing",
                  list(evidence_class = "C", locked_ids = locked_ids,
                       reason = "An independent final EC review record is required."))
      stop("An explicit final_review record is required for eligible locked ECs.",
           call. = FALSE)
    }
    out <- if (needed) {
      list(eligible = TRUE, reason = "legacy_synthetic_sources_assumed_harmonized",
           provenance = "legacy_prototype_DGP_assumption_not_clinical_review",
           reviewed_ids = locked_ids, review_stage = "final",
           outcome_blind = TRUE, record_supplied = FALSE,
           status = "legacy_synthetic_assumption", clinical_review_verified = FALSE,
           evidence_class = "C",
           evidence_gaps = "independent_final_review_record_not_supplied")
    } else {
      list(eligible = FALSE,
           reason = if (!operational_eligible) "operational_ec_ineligible" else "no_locked_ec",
           provenance = "final_review_not_required_for_excluded_ec_use",
           reviewed_ids = locked_ids, review_stage = "final",
           outcome_blind = TRUE, record_supplied = FALSE,
           status = "not_required", clinical_review_verified = FALSE,
           evidence_class = NA_character_, evidence_gaps = character())
    }
  } else {
    required <- c("eligible", "reason", "provenance", "reviewed_ids")
    if (!is.list(final_review) || is.null(names(final_review)) ||
        anyNA(names(final_review)) || any(!nzchar(names(final_review))) ||
        anyDuplicated(names(final_review)) ||
        !all(required %in% names(final_review))) {
      stop("final_review needs unique named eligible, reason, provenance and reviewed_ids fields.",
           call. = FALSE)
    }
    eligible <- final_review[["eligible"]]
    if (!is.logical(eligible) || length(eligible) != 1L || is.na(eligible)) {
      stop("final_review$eligible must be one nonmissing logical value.", call. = FALSE)
    }
    for (field in c("reason", "provenance")) {
      value <- final_review[[field]]
      if (!is.character(value) || length(value) != 1L || is.na(value) ||
          !nzchar(trimws(value))) {
        stop("final_review$", field, " must be a nonempty string.", call. = FALSE)
      }
    }
    reviewed_ids <- final_review[["reviewed_ids"]]
    if (!is.character(reviewed_ids) || anyNA(reviewed_ids) ||
        any(!nzchar(reviewed_ids)) || anyDuplicated(reviewed_ids) ||
        !setequal(reviewed_ids, locked_ids)) {
      stop("The final review must cover exactly the immutable locked EC IDs.",
           call. = FALSE)
    }
    review_stage <- final_review[["review_stage"]]
    outcome_blind <- final_review[["outcome_blind"]]
    if (require_explicit && needed &&
        (is.null(review_stage) || is.null(outcome_blind))) {
      stop("The design final review must declare review_stage='final' and outcome_blind=TRUE.",
           call. = FALSE)
    }
    if (!is.null(review_stage) && (!is.character(review_stage) ||
        length(review_stage) != 1L || is.na(review_stage) || review_stage != "final")) {
      stop("An operational review cannot substitute for a final-stage review.",
           call. = FALSE)
    }
    if (!is.null(outcome_blind) && (!is.logical(outcome_blind) ||
        length(outcome_blind) != 1L || is.na(outcome_blind) || !outcome_blind)) {
      stop("An explicit final review must be outcome-blind.", call. = FALSE)
    }
    gaps <- c(if (is.null(review_stage)) "final_stage_not_explicit_in_record",
              if (is.null(outcome_blind)) "outcome_blind_provenance_not_explicit")
    out <- list(eligible = eligible, reason = final_review[["reason"]],
                provenance = final_review[["provenance"]],
                reviewed_ids = reviewed_ids,
                review_stage = if (is.null(review_stage)) "final_by_interface_context" else review_stage,
                outcome_blind = if (is.null(outcome_blind)) NA else outcome_blind,
                record_supplied = TRUE,
                status = if (eligible) "explicit_accepted" else "explicit_rejected",
                clinical_review_verified = FALSE,
                evidence_class = if (length(gaps)) "C" else NA_character_,
                evidence_gaps = gaps)
  }
  out$effective_eligible <- needed && out$eligible
  out$clinical_criteria_evaluation <- "external_record_only_not_implemented_here"
  audit_event(audit, "final_analysis", "final_ec_usability_review", out)
  out
}

# Internal hybrid estimate: the source model uses baselines only.
# Resampled repeated IDs are intentionally retained, not collapsed.
prototype_hybrid_estimate <- function(trial, external, config, stage,
                                      audit = NULL, fit_faults = list(),
                                      fail_weights = FALSE) {
  baseline_names <- c("id", config$covariates)
  fit <- fit_prototype_source(trial[, baseline_names, drop = FALSE],
                              external[, baseline_names, drop = FALSE],
                              config, stage, audit, fit_faults)
  if (isTRUE(fail_weights)) {
    stop_prototype_numerical(stage, "Injected final weighting failure.")
  }
  w <- source_odds_weights(fit, external[, baseline_names, drop = FALSE],
                           config, stage, audit)
  mix <- mix_prototype_ate(trial$Y[trial$arm == "E"],
                           trial$Y[trial$arm == "CC"], external$Y,
                           w$weights, config$rho_min)
  if (!is.finite(w$ess) || abs(w$ess - mix$ess) > 1e-8 * max(1, mix$ess)) {
    stop("Internal mismatch between weighting and analysis ESS.", call. = FALSE)
  }
  list(mix = mix, fit = fit, weight_info = w,
       weights = data.frame(id = external$id, raw_weight = w$raw,
                            weight = w$weights, source_logit = w$logit,
                            source_prob = w$prob, stringsAsFactors = FALSE))
}

# Purpose: run one fixed analysis branch's stratified bootstrap.
# Output retains every attempted draw, its indices and any numerical failure.
# No draw replacement, deletion, branch switching or EC re-selection occurs.
bootstrap_prototype_ate <- function(trial, external, config, stream, branch,
                                     audit = NULL, faults = list()) {
  if (!branch %in% c("hybrid", "cc_only")) {
    stop("Unknown bootstrap branch.", call. = FALSE)
  }
  e <- trial[trial$arm == "E", , drop = FALSE]
  cc <- trial[trial$arm == "CC", , drop = FALSE]
  rows <- vector("list", config$B_boot)
  indices <- vector("list", config$B_boot)
  failed <- NULL
  with_prototype_rng(stream, {
    for (b in seq_len(config$B_boot)) {
      index <- list(E = sample.int(nrow(e), nrow(e), replace = TRUE),
                    CC = sample.int(nrow(cc), nrow(cc), replace = TRUE),
                    EC = if (branch == "hybrid") {
                      sample.int(nrow(external), nrow(external), replace = TRUE)
                    } else integer())
      indices[[b]] <- index
      trial_b <- rbind(e[index$E, , drop = FALSE], cc[index$CC, , drop = FALSE])
      attempt <- tryCatch({
        if (prototype_fault(faults, if (branch == "hybrid") {
          "hybrid_bootstrap"
        } else "cc_bootstrap")) {
          stop_prototype_numerical(paste0("bootstrap_", branch),
                                   paste("Injected", branch, "bootstrap failure."))
        }
        if (branch == "hybrid") {
          ec_b <- external[index$EC, , drop = FALSE]
          point <- prototype_hybrid_estimate(
            trial_b, ec_b, config, paste0("bootstrap_hybrid_", b), audit,
            fit_faults = if (is.null(faults[["bootstrap_fit"]])) list() else faults[["bootstrap_fit"]])
          point$mix$estimate
        } else {
          mix_prototype_ate(trial_b$Y[trial_b$arm == "E"],
                            trial_b$Y[trial_b$arm == "CC"],
                            rho_min = config$rho_min)$estimate
        }
      }, tsah_numerical_failure = function(e) e)
      if (inherits(attempt, "tsah_numerical_failure")) {
        failed <- conditionMessage(attempt)
        rows[[b]] <- data.frame(branch = branch, draw = b, estimate = NA_real_,
                                 valid = FALSE, reason = failed,
                                 stringsAsFactors = FALSE)
        audit_event(audit, "final_analysis", "bootstrap_numerical_failure",
                    list(branch = branch, draw = b, reason = failed))
        break
      }
      if (length(attempt) != 1L || !is.numeric(attempt) || !is.finite(attempt)) {
        # A finite-data estimate should be scalar finite. This is a software
        # invariant, not permission to silently change a statistical branch.
        stop("Bootstrap estimator returned an invalid value.", call. = FALSE)
      }
      rows[[b]] <- data.frame(branch = branch, draw = b, estimate = attempt,
                               valid = TRUE, reason = "", stringsAsFactors = FALSE)
    }
  })
  keep <- !vapply(rows, is.null, logical(1))
  draws <- if (any(keep)) do.call(rbind, rows[keep]) else prototype_empty_bootstrap()
  indices <- indices[keep]
  se <- if (is.null(failed) && nrow(draws) == config$B_boot) {
    stats::sd(draws$estimate)
  } else NA_real_
  if (is.null(failed) && (!is.finite(se) || se <= 0)) {
    failed <- paste0(branch, " bootstrap SE is nonfinite or nonpositive.")
    audit_event(audit, "final_analysis", "bootstrap_invalid_se",
                list(branch = branch, requested = config$B_boot,
                     completed = nrow(draws), se = se))
  }
  list(draws = draws, indices = indices, se = se,
       successful = is.null(failed), failure_reason = failed)
}

# Purpose: implement the prespecified final ATE test and whole-analysis recovery.
# Inputs: completed Stage 2 E/CC outcomes and the immutable locked EC set.
# Output: point/inference, a known decision, branch status and bootstrap evidence.
analyze_stage2 <- function(trial, locked_ec, config, streams, audit = NULL,
                           ec_eligible = TRUE, faults = list(),
                           final_review = NULL) {
  validate_prototype_analysis_data(trial, locked_ec, config)
  if (!is.logical(ec_eligible) || length(ec_eligible) != 1L || is.na(ec_eligible)) {
    stop("ec_eligible must be one nonmissing logical value.", call. = FALSE)
  }
  if (is.null(streams$bootstrap_hybrid) || is.null(streams$bootstrap_cc)) {
    stop("Independent hybrid and CC bootstrap streams are required.", call. = FALSE)
  }
  locked_ids <- locked_ec$id
  # The legacy debug entry keeps its historical synthetic assumption only when
  # no record is supplied; the new design entry below forbids that default.
  review <- resolve_prototype_final_review(final_review, locked_ids, ec_eligible,
                                           audit, require_explicit = FALSE)
  audit_event(audit, "final_analysis", "started",
              list(n_e = sum(trial$arm == "E"), n_cc = sum(trial$arm == "CC"),
                   n_locked_ec = nrow(locked_ec), ec_eligible = ec_eligible))
  reasons <- character()
  all_draws <- prototype_empty_bootstrap()
  all_indices <- list(hybrid = list(), cc_only = list())
  hybrid_attempt <- NULL
  use_ec <- nrow(locked_ec) > 0L && ec_eligible && review$eligible
  if (!nrow(locked_ec)) {
    reasons <- c(reasons, "no_locked_ec")
  } else if (!ec_eligible) {
    reasons <- c(reasons, "operational_ec_ineligible")
  } else if (!review$eligible) {
    reasons <- c(reasons, "final_review_rejected")
    audit_event(audit, "final_analysis", "ec_review_rejected",
                list(reason = review$reason, provenance = review$provenance,
                     locked_ids = locked_ids))
  } else if (prototype_fault(faults, "final_review")) {
    reasons <- c(reasons, "final_review_rejected")
    use_ec <- FALSE
    audit_event(audit, "final_analysis", "ec_review_rejected",
                list(reason = "Injected outcome-blind final usability rejection.",
                     locked_ids = locked_ids))
    review$effective_eligible <- FALSE
    review$status <- "test_injected_rejection"
  }

  fit <- NULL
  final_weights <- prototype_empty_final_weights()
  balance <- NULL
  branch <- "cc_only"
  result_mix <- NULL
  se <- NA_real_
  inference_valid <- FALSE

  if (use_ec) {
    hybrid_attempt <- tryCatch(
      prototype_hybrid_estimate(
        trial, locked_ec, config, "final", audit,
        fit_faults = if (is.null(faults[["final"]])) list() else faults[["final"]],
        fail_weights = prototype_fault(faults, "final_weights")),
      tsah_numerical_failure = function(e) e)
    if (inherits(hybrid_attempt, "tsah_numerical_failure")) {
      reason <- paste0("final_hybrid_numerical_failure: ", conditionMessage(hybrid_attempt))
      reasons <- c(reasons, reason)
      audit_event(audit, "final_analysis", "whole_analysis_cc_fallback",
                  list(reason = reason))
      hybrid_attempt <- list(failure_reason = conditionMessage(hybrid_attempt))
    } else {
      hboot <- bootstrap_prototype_ate(trial, locked_ec, config,
                                       streams$bootstrap_hybrid, "hybrid", audit, faults)
      all_draws <- rbind(all_draws, hboot$draws)
      all_indices$hybrid <- hboot$indices
      hybrid_attempt$bootstrap <- hboot
      if (hboot$successful) {
        branch <- "hybrid"
        result_mix <- hybrid_attempt$mix
        fit <- hybrid_attempt$fit
        final_weights <- hybrid_attempt$weights
        balance <- prototype_balance(trial, locked_ec, final_weights$weight, config)
        se <- hboot$se
        inference_valid <- TRUE
      } else {
        reasons <- c(reasons, paste0("hybrid_bootstrap_failure: ", hboot$failure_reason))
        audit_event(audit, "final_analysis", "whole_analysis_cc_fallback",
                    list(reason = hboot$failure_reason,
                         hybrid_attempted_draws = nrow(hboot$draws)))
      }
    }
  }

  if (branch == "cc_only") {
    # Recompute both point and complete bootstrap from ALL randomized CCs.
    # Neither locked membership nor enrollment is changed by fallback.
    result_mix <- mix_prototype_ate(trial$Y[trial$arm == "E"],
                                    trial$Y[trial$arm == "CC"],
                                    rho_min = config$rho_min)
    ccboot <- bootstrap_prototype_ate(trial, locked_ec, config,
                                      streams$bootstrap_cc, "cc_only", audit, faults)
    all_draws <- rbind(all_draws, ccboot$draws)
    all_indices$cc_only <- ccboot$indices
    se <- ccboot$se
    inference_valid <- ccboot$successful
    if (!inference_valid) {
      reasons <- c(reasons, paste0("cc_only_inference_failure: ", ccboot$failure_reason))
      audit_event(audit, "final_analysis", "terminal_no_valid_inference",
                  list(reason = ccboot$failure_reason, phi2 = 0L,
                       point_estimate = result_mix$estimate))
    }
  }

  estimate <- result_mix$estimate
  if (inference_valid) {
    # Section 6.3: the primary interval uses the frozen one-sided threshold.
    # Keep explicit 90% aliases for existing result readers.
    critical <- stats::qnorm(1 - config$alpha_star)
    ci_critical <- critical
    ci90_critical <- stats::qnorm(.95)
    z <- estimate / se
    ci_lower <- estimate - ci_critical * se
    ci_upper <- estimate + ci_critical * se
    ci90_lower <- estimate - ci90_critical * se
    ci90_upper <- estimate + ci90_critical * se
    p <- stats::pnorm(z, lower.tail = FALSE)
    phi2 <- as.integer(z > critical)
  } else {
    se <- z <- ci_lower <- ci_upper <- ci90_lower <- ci90_upper <- p <- NA_real_
    phi2 <- 0L
  }
  if (!identical(locked_ids, locked_ec$id)) {
    stop("Internal error: final analysis changed locked EC membership.", call. = FALSE)
  }
  status <- if (inference_valid) branch else "no_valid_inference"
  audit_event(audit, "final_analysis", "completed",
              list(analysis_status = status, analysis_branch = branch,
                   estimate = estimate, se = se, ci_available = inference_valid,
                   ci_lower = ci_lower, ci_upper = ci_upper, ci_level = 1 - 2 * config$alpha_star,
                   ci90_lower = ci90_lower, ci90_upper = ci90_upper,
                   phi2 = phi2, fallback_reasons = unique(reasons),
                   locked_ids_unchanged = TRUE))
  list(estimate = estimate, se = se, ci_lower = ci_lower, ci_upper = ci_upper,
       ci_level = 1 - 2 * config$alpha_star, ci90_lower = ci90_lower, ci90_upper = ci90_upper,
       p_one_sided = p, z = z, phi2 = phi2, ci_available = inference_valid,
       analysis_status = status, analysis_branch = branch,
       fallback_reason = if (length(reasons)) paste(unique(reasons), collapse = "; ") else NA_character_,
       fallback_events = unique(reasons),
       # Final EC ESS is reported only when ECs enter the final estimator.
       # A CC-only result must not relabel an unavailable operational/final
       # quantity as a measured zero. Planning/operational empty ESS remains
       # separately recorded by those stages.
       ess_final = if (branch == "hybrid") result_mix$ess else NA_real_,
       ess_final_status = if (branch == "hybrid") "used_hybrid" else "not_used_cc_only",
       omega_ec = result_mix$omega_ec, omega_cc = result_mix$omega_cc,
       means = result_mix[c("mu_e", "mu_cc", "mu_ec", "mu_control")],
       weights = final_weights, fit = fit, balance = balance,
       bootstrap = all_draws, bootstrap_indices = all_indices,
       hybrid_attempt = hybrid_attempt, locked_ids = locked_ids,
       final_review = review)
}

# Purpose: expose D6 final analysis without DGP or a simulation runner.
# Inputs: completed randomized outcomes, locked EC outcomes/IDs, fixed M and
# legacy config, streams, final CC target, operational eligibility and an
# independent final review record. Both completed enrollment targets are checked.
# Output: the unchanged analysis result plus input-integrity/review provenance.
# Eligible nonempty ECs require an explicit final record; no synthetic default
# is carried into this shared design interface. No clinical review is invented.
analyze_locked_stage2 <- function(trial, locked_ec, locked_ids, M, config, streams,
                                  n_cc_final,
                                  operational_eligible = TRUE,
                                  final_review = NULL, audit = NULL,
                                  faults = list()) {
  prototype_count(M, "M", 1L)
  if (missing(n_cc_final)) {
    stop("The locked final CC enrollment target n_cc_final is required.", call. = FALSE)
  }
  prototype_count(n_cc_final, "n_cc_final", 1L)
  if (!is.list(config) || is.null(config[["M"]]) || length(config[["M"]]) != 1L ||
      !is.numeric(config[["M"]]) || !is.finite(config[["M"]]) || config[["M"]] != M) {
    stop("M must agree with the existing fixed design configuration.", call. = FALSE)
  }
  validate_prototype_analysis_data(trial, locked_ec, config)
  if (!is.character(locked_ids) || anyNA(locked_ids) ||
      any(!nzchar(locked_ids)) || anyDuplicated(locked_ids) ||
      !setequal(locked_ids, locked_ec$id)) {
    stop("Final EC rows must match exactly the immutable locked ID snapshot.",
         call. = FALSE)
  }
  # Validate an independent final record before any fitting/bootstrap call.
  # This is a pure metadata check; analyze_stage2 records its normalized audit.
  if (is.null(final_review) && isTRUE(operational_eligible) && length(locked_ids)) {
    audit_event(audit, "final_analysis", "final_review_missing",
                list(evidence_class = "C", locked_ids = locked_ids,
                     reason = "An independent final EC review record is required."))
  }
  resolve_prototype_final_review(final_review, locked_ids, operational_eligible,
                                 audit = NULL, require_explicit = TRUE)
  n_e <- sum(trial$arm == "E")
  n_cc <- sum(trial$arm == "CC")
  if (n_cc != n_cc_final) {
    stop("Observed CC enrollment does not equal the locked final CC target.",
         call. = FALSE)
  }
  integrity <- list(M = M, n_e = n_e, n_cc = n_cc,
                    n_cc_final = n_cc_final,
                    final_cc_target_supplied = TRUE,
                    locked_ids = locked_ids,
                    input_row_order_preserved = TRUE,
                    lock_membership_verified = TRUE,
                    enrollment_target_verified = TRUE)
  audit_event(audit, "final_analysis", "locked_final_inputs_verified", integrity)
  out <- analyze_stage2(trial, locked_ec, config, streams, audit,
                        ec_eligible = operational_eligible, faults = faults,
                        final_review = final_review)
  out$input_integrity <- integrity
  out
}
