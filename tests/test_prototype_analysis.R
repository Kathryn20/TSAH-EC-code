# Base-R unit tests for one fixed final-analysis fixture. These checks do not
# estimate power, Type I error, coverage, or any complete-design probability.
source("R/common/runtime_support.R")
source("R/design/design_config.R")
source("R/simulation/data_generation.R")
source("R/design/source_ps.R")
source("R/design/final_analysis.R")

run_prototype_analysis_tests <- function() {
  checks <- 0L
  check <- function(...) {
    stopifnot(...)
    checks <<- checks + 1L
  }
  expected_error <- function(expr) {
    e <- tryCatch(force(expr), error = function(e) e)
    check(inherits(e, "error"), !inherits(e, "tsah_numerical_failure"))
    invisible(e)
  }

  # Independent hand calculation of unequal-weight ESS and hybrid mixing.
  m <- mix_prototype_ate(c(1, 1, 0, 1), c(0, 1, 0), c(1, 0, 1),
                         c(1, 2, 3), .1)
  ess <- 36 / 14
  omega <- ess / (3 + ess)
  expected <- .75 - ((1 - omega) / 3 + omega * 4 / 6)
  check(abs(m$ess - ess) < 1e-12, abs(m$estimate - expected) < 1e-12)
  # A common scaling factor must not change weighted means or ESS.
  large <- mix_prototype_ate(c(1, 1, 0, 1), c(0, 1, 0), c(1, 0, 1),
                             c(1, 2, 3) * 1e300, .1)
  check(abs(large$estimate - m$estimate) < 1e-12,
        abs(large$ess - m$ess) < 1e-12)
  cap <- mix_prototype_ate(c(1, 0), 0, rep(1, 100), rep(1, 100), .25)
  check(cap$omega_ec == .75, cap$omega_cc == .25)
  cc_only <- mix_prototype_ate(c(1, 0, 1), c(0, 1), rho_min = .1)
  check(cc_only$omega_ec == 0, cc_only$ess == 0,
        is.na(cc_only$mu_ec), abs(cc_only$estimate - 1 / 6) < 1e-12)
  expected_error(mix_prototype_ate(c(1, 0), 0, 1, 0, .1))
  expected_error(mix_prototype_ate(c(1, 2), 0, rho_min = .1))

  cfg <- prototype_config(M = 24L, n_H = 120L, B = 5L,
                           B_boot = 8L, seed = 404L)
  streams <- make_prototype_streams(cfg$seed)
  d <- generate_prototype_data(cfg, streams)
  trial <- d$trial_candidates[seq_len(42L), , drop = FALSE]
  trial$arm <- c(rep("E", 24L), rep("CC", 18L))
  trial$Y <- c(rep(c(1, 1, 0, 1, 0, 1), 4L), rep(c(0, 1, 0), 6L))
  external <- d$historical[seq_len(60L), , drop = FALSE]
  external$Y <- rep(c(0, 1, 0, 1, 1), 12L)
  ids_before <- external$id
  trial_before <- trial
  audit <- new_prototype_audit(cfg)
  hybrid <- analyze_stage2(trial, external, cfg, streams, audit)
  critical <- qnorm(1 - cfg$alpha_star)
  supporting_critical <- qnorm(.95)
  check(hybrid$analysis_status == "hybrid", hybrid$ci_available,
        hybrid$omega_ec > 0, hybrid$omega_ec <= 1 - cfg$rho_min,
        hybrid$se > 0, nrow(hybrid$bootstrap) == cfg$B_boot,
        all(hybrid$bootstrap$valid), hybrid$ess_final_status == "used_hybrid")
  check(abs(hybrid$ci_lower - (hybrid$estimate - critical * hybrid$se)) < 1e-12,
        abs(hybrid$ci_upper - (hybrid$estimate + critical * hybrid$se)) < 1e-12,
        hybrid$ci_level == 1 - 2 * cfg$alpha_star,
        abs(hybrid$ci90_lower - (hybrid$estimate - supporting_critical * hybrid$se)) < 1e-12,
        abs(hybrid$ci90_upper - (hybrid$estimate + supporting_critical * hybrid$se)) < 1e-12,
        hybrid$ci_lower <= hybrid$ci90_lower, hybrid$ci_upper >= hybrid$ci90_upper,
        hybrid$phi2 == as.integer(hybrid$ci_lower > 0))
  check(identical(external$id, ids_before), identical(trial, trial_before),
        identical(hybrid$locked_ids, ids_before))
  check(hybrid$final_review$status == "legacy_synthetic_assumption",
        hybrid$final_review$evidence_class == "C",
        !hybrid$final_review$record_supplied,
        !hybrid$final_review$clinical_review_verified)

  final_fits <- Filter(function(e) identical(e$stage, "final") &&
                         identical(e$event, "source_fit_attempt"), audit$events)
  check(length(final_fits) >= 1L,
        all(vapply(final_fits, function(e) e$details$n_trial_rows == 42L,
                   logical(1))),
        all(vapply(final_fits, function(e) e$details$n_history_rows == 60L,
                   logical(1))))

  # Resampling a unique EC set creates repeated observations. Its multiplicity
  # must survive both refitting and weighting, not collapse back to unique IDs.
  bidx <- hybrid$bootstrap_indices$hybrid
  check(length(bidx) == cfg$B_boot,
        all(vapply(bidx, function(z) length(z$EC) == nrow(external), logical(1))),
        any(vapply(bidx, function(z) anyDuplicated(z$EC) > 0L, logical(1))))
  events <- audit$events
  boot_weights <- Filter(function(e) grepl("^bootstrap_hybrid_", e$stage) &&
                            identical(e$event, "source_weights"), events)
  check(length(boot_weights) == cfg$B_boot,
        all(vapply(boot_weights, function(e) e$details$n_rows == 60L, logical(1))),
        any(vapply(boot_weights, function(e) e$details$n_unique_ids < 60L, logical(1))))

  # The separate fixed CC stream makes a whole-analysis redo exactly match a
  # direct CC-only analysis. All 18 CCs are used, although n_CC < M=24.
  direct_cc <- analyze_stage2(trial, external, cfg, streams, ec_eligible = FALSE)
  final_fit_failure <- analyze_stage2(trial, external, cfg, streams,
    faults = list(final = list(mle_fit = TRUE, firth_fit = TRUE)))
  final_weight_failure <- analyze_stage2(trial, external, cfg, streams,
    faults = list(final_weights = TRUE))
  final_review_failure <- analyze_stage2(trial, external, cfg, streams,
    faults = list(final_review = TRUE))
  for (z in list(final_fit_failure, final_weight_failure, final_review_failure)) {
    check(z$analysis_status == "cc_only", z$omega_ec == 0,
          is.na(z$ess_final), z$ess_final_status == "not_used_cc_only",
          identical(z$estimate, direct_cc$estimate), identical(z$se, direct_cc$se),
          identical(z$ci_lower, direct_cc$ci_lower), identical(z$ci_upper, direct_cc$ci_upper),
          identical(z$ci90_lower, direct_cc$ci90_lower), identical(z$ci90_upper, direct_cc$ci90_upper),
          identical(z$bootstrap_indices$cc_only, direct_cc$bootstrap_indices$cc_only),
          identical(z$locked_ids, ids_before), nrow(z$weights) == 0L)
  }

  # A controlled SE distinguishes the manuscript's primary 90% interval from
  # a 95% interval while retaining the one-sided .05 decision.
  edge_trial <- trial
  edge_trial$Y <- c(rep(1, 12L), rep(0, 12L), rep(1, 7L), rep(0, 11L))
  edge <- new.env(parent = globalenv())
  sys.source("R/design/final_analysis.R", envir = edge)
  edge$bootstrap_prototype_ate <- function(...) list(successful = TRUE, se = .06,
    draws = direct_cc$bootstrap, indices = direct_cc$bootstrap_indices$cc_only)
  edge_result <- edge$analyze_stage2(edge_trial, external[FALSE, , drop = FALSE], cfg, streams)
  check(abs(edge_result$estimate - 1 / 9) < 1e-12,
        edge_result$z > qnorm(.95), edge_result$z < qnorm(.975),
        edge_result$phi2 == 1L, edge_result$ci_lower > 0, edge_result$ci90_lower > 0)

  # D6 exposes a data-only design interface. It requires both locked targets
  # and an independent final review for a nonempty, operationally eligible set.
  explicit_review <- list(eligible = TRUE, reason = "final_review_test_fixture",
    provenance = "explicit_test_record_not_a_clinical_review",
    reviewed_ids = ids_before, review_stage = "final", outcome_blind = TRUE)
  accepted <- analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = explicit_review)
  check(identical(accepted$estimate, hybrid$estimate), identical(accepted$se, hybrid$se),
        identical(accepted$weights, hybrid$weights),
        identical(accepted$bootstrap_indices, hybrid$bootstrap_indices),
        accepted$final_review$status == "explicit_accepted",
        accepted$final_review$record_supplied,
        accepted$input_integrity$enrollment_target_verified,
        accepted$input_integrity$lock_membership_verified)
  reject_review <- explicit_review
  reject_review$eligible <- FALSE
  reject_review$reason <- "endpoint_harmonization_rejected_in_test_record"
  rejected <- analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = reject_review)
  check(rejected$analysis_status == "cc_only", rejected$omega_ec == 0,
        identical(rejected$estimate, direct_cc$estimate),
        identical(rejected$se, direct_cc$se),
        identical(rejected$bootstrap_indices, direct_cc$bootstrap_indices),
        identical(rejected$locked_ids, ids_before),
        rejected$final_review$status == "explicit_rejected",
        rejected$final_review$provenance == reject_review$provenance,
        rejected$input_integrity$n_cc == 18L)
  operational_reject <- analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, operational_eligible = FALSE)
  check(operational_reject$analysis_status == "cc_only",
        operational_reject$final_review$status == "not_required",
        identical(operational_reject$estimate, direct_cc$estimate),
        identical(operational_reject$locked_ids, ids_before))
  short_record <- explicit_review[c("eligible", "reason", "provenance", "reviewed_ids")]
  recorded_gap <- analyze_stage2(trial, external, cfg, streams,
                                 final_review = short_record)
  check(recorded_gap$final_review$evidence_class == "C",
        length(recorded_gap$final_review$evidence_gaps) == 2L,
        identical(recorded_gap$estimate, hybrid$estimate))

  # Missing provenance declarations stay C only in the compatibility API.
  # The strict design entry cannot borrow EC on an incomplete final record.
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = short_record))
  no_stage <- explicit_review
  no_stage$review_stage <- NULL
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = no_stage))
  no_blind <- explicit_review
  no_blind$outcome_blind <- NULL
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = no_blind))

  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L))
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, final_review = explicit_review))
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 19L, final_review = explicit_review))
  expected_error(analyze_locked_stage2(trial, external, ids_before[-1L], cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = explicit_review))
  bad_review <- explicit_review
  bad_review$provenance <- ""
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = bad_review))
  duplicate_review <- c(explicit_review, list(eligible = FALSE))
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = duplicate_review))
  bad_review <- explicit_review
  bad_review$review_stage <- "operational"
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = bad_review))
  bad_review <- explicit_review
  bad_review$outcome_blind <- FALSE
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = bad_review))
  bad_review <- explicit_review
  bad_review$reviewed_ids <- ids_before[-1L]
  expected_error(analyze_locked_stage2(trial, external, ids_before, cfg$M,
    cfg, streams, n_cc_final = 18L, final_review = bad_review))

  # Force failure on the THIRD hybrid resample after two successful estimates.
  # All three attempts remain in evidence; the algorithm then performs a full
  # CC-only bootstrap, without dropping/replacing that failed hybrid draw.
  isolated <- new.env(parent = globalenv())
  sys.source("R/design/final_analysis.R", envir = isolated)
  original_fit <- fit_prototype_source
  count <- 0L
  isolated$fit_prototype_source <- function(trial, historical, config, stage,
                                            audit = NULL, faults = list()) {
    if (grepl("^bootstrap_hybrid_", stage)) {
      count <<- count + 1L
      if (count == 3L) stop_prototype_numerical(stage, "test_third_draw_failure")
    }
    original_fit(trial, historical, config, stage, audit, faults)
  }
  failed_hybrid <- isolated$analyze_stage2(trial, external, cfg, streams)
  hrows <- failed_hybrid$bootstrap[failed_hybrid$bootstrap$branch == "hybrid", ]
  crows <- failed_hybrid$bootstrap[failed_hybrid$bootstrap$branch == "cc_only", ]
  check(count == 3L, nrow(hrows) == 3L, identical(hrows$valid, c(TRUE, TRUE, FALSE)),
        nrow(crows) == cfg$B_boot, all(crows$valid),
        length(failed_hybrid$bootstrap_indices$hybrid) == 3L,
        identical(failed_hybrid$estimate, direct_cc$estimate),
        identical(failed_hybrid$se, direct_cc$se),
        failed_hybrid$analysis_status == "cc_only")

  # Software errors are not fallback outcomes.
  isolated$fit_prototype_source <- function(...) stop("PROGRAMMING_ERROR_SENTINEL")
  bug <- expected_error(isolated$analyze_stage2(trial, external, cfg, streams))
  check(grepl("PROGRAMMING_ERROR_SENTINEL", conditionMessage(bug)))
  bad_y <- trial
  bad_y$Y[1L] <- NA_real_
  expected_error(analyze_stage2(bad_y, external, cfg, streams))

  # All deterministic outcomes make bootstrap SE=0. Even a point estimate of
  # one cannot be labeled a positive test when no valid inference is available.
  deterministic <- trial
  deterministic$Y <- as.numeric(deterministic$arm == "E")
  empty <- external[FALSE, , drop = FALSE]
  terminal <- analyze_stage2(deterministic, empty, cfg, streams)
  check(terminal$analysis_status == "no_valid_inference", terminal$phi2 == 0L,
        !terminal$ci_available, terminal$estimate == 1,
        is.na(terminal$ess_final), terminal$ess_final_status == "not_used_cc_only",
        is.na(terminal$se), is.na(terminal$p_one_sided),
        is.na(terminal$ci_lower), is.na(terminal$ci_upper),
        is.na(terminal$ci90_lower), is.na(terminal$ci90_upper), terminal$ci_level == 1 - 2 * cfg$alpha_star,
        length(terminal$bootstrap_indices$cc_only) == cfg$B_boot)
  terminal_design <- analyze_locked_stage2(deterministic, empty, character(),
    cfg$M, cfg, streams, n_cc_final = 18L)
  check(terminal_design$analysis_status == "no_valid_inference",
        terminal_design$phi2 == 0L, !terminal_design$ci_available,
        is.na(terminal_design$ci_lower), is.na(terminal_design$ci90_lower),
        terminal_design$estimate == 1,
        terminal_design$input_integrity$enrollment_target_verified)
  injected_terminal <- analyze_stage2(trial, external, cfg, streams,
    ec_eligible = FALSE, faults = list(cc_bootstrap = TRUE))
  check(injected_terminal$analysis_status == "no_valid_inference",
        injected_terminal$phi2 == 0L, !injected_terminal$ci_available,
        identical(injected_terminal$estimate, direct_cc$estimate),
        nrow(injected_terminal$bootstrap) == 1L,
        !injected_terminal$bootstrap$valid[1L])

  # Analysis RNG does not contaminate the caller; rerunning a fixed stream
  # produces the same estimates, resamples and branch.
  set.seed(7001L)
  state_before <- .Random.seed
  replay <- analyze_stage2(trial, external, cfg, streams)
  check(identical(.Random.seed, state_before),
        identical(replay$estimate, hybrid$estimate), identical(replay$se, hybrid$se),
        identical(replay$bootstrap_indices, hybrid$bootstrap_indices))
  cat("Prototype final-analysis tests passed:", checks, "checks.\n")
  invisible(checks)
}

run_prototype_analysis_tests()
