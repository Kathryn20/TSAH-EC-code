# Focused base-R tests for the new DGP, source model and weighting contracts.
# Run from repository root: /opt/homebrew/bin/Rscript tests/test_prototype_data_source.R
run_prototype_data_source_tests <- function() {
  checks <- 0L
  check <- function(ok, message) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop(paste("Data/source test failed:", message), call. = FALSE)
  }
  caught <- function(expr) tryCatch({ force(expr); NULL }, error = identity)
  cfg <- prototype_config(B = 3L, B_boot = 5L)
  streams <- make_prototype_streams(cfg$seed)
  set.seed(2026)
  old_rng <- .Random.seed
  dat <- generate_prototype_data(cfg, streams)
  same <- generate_prototype_data(cfg, streams)
  check(identical(dat, same), "same streams reproduce all DGP inputs and truth")
  check(identical(old_rng, .Random.seed), "data generation restores caller RNG")
  check(nrow(dat$stage1) == 49L && nrow(dat$historical) == 230L &&
        nrow(dat$trial_candidates) == 104L, "specified sample counts")
  check(!any(vapply(dat[c("stage1", "historical", "trial_candidates")],
                   function(z) "Y" %in% names(z), logical(1))), "no outcomes before lock")
  check(max(abs(dat$truth$achieved - c(.45, .60))) < 1e-9 && abs(dat$truth$tau - .15) < 1e-12,
        "deterministic marginal risk/ATE calibration")
  null <- calibrate_prototype_truth(prototype_config(scenario = "H0", B = 3, B_boot = 5))
  check(null$betaT == 0 && null$tau == 0 && max(abs(null$achieved - .45)) < 1e-9,
        "null generating truth")
  no_history <- generate_prototype_data(prototype_config(n_H = 0L, B = 3L, B_boot = 5L), streams)
  check(nrow(no_history$historical) == 0L, "empty historical pool valid")
  trial <- dat$trial_candidates[1:40, c("id", cfg$covariates)]
  hist <- trial; hist$id <- paste0("Hpaired_", seq_len(nrow(hist)))
  fit <- fit_prototype_source(trial, hist, cfg, "test_paired")
  scores <- prototype_source_scores(fit, hist)
  check(identical(fit$method, "mle") && length(fit$attempts) == 1L,
        "ordinary fit retained when no separation")
  check(max(abs(scores$prob - .5)) < 1e-10, "paired source samples have constant .5 score")
  augmented_trial <- trial; augmented_trial$Y <- 0L
  augmented_hist <- hist; augmented_hist$Y <- 1L
  fit_y <- fit_prototype_source(augmented_trial, augmented_hist, cfg, "test_blind")
  check(identical(fit$model$coefficients, fit_y$model$coefficients),
        "source model never reads Y")
  weighted <- source_odds_weights(fit, hist, cfg, "test_weight")
  check(max(abs(weighted$weights - 1)) < 1e-10 && abs(weighted$ess - nrow(hist)) < 1e-9,
        "equal odds weights give full sample ESS")
  duplicates <- hist[c(1L, 1L, 2L), ]
  repeated <- source_odds_weights(fit, duplicates, cfg, "test_bootstrap_rows")
  check(length(repeated$weights) == 3L && abs(repeated$ess - 3) < 1e-9 &&
        identical(repeated$ids, duplicates$id), "bootstrap repeated EC rows remain separate")
  empty <- source_odds_weights(NULL, hist[0, ], cfg, "test_empty")
  check(empty$ess == 0 && length(empty$weights) == 0L, "true empty-pool ESS is zero")
  separated_trial <- trial; separated_trial$X1 <- 1L
  separated_hist <- hist; separated_hist$X1 <- 0L
  firth <- fit_prototype_source(separated_trial, separated_hist, cfg, "test_separation")
  fp <- prototype_source_scores(firth, rbind(separated_trial, separated_hist))$prob
  check(firth$method == "firth" && length(firth$attempts) == 2L,
        "real complete separation causes one Firth retry")
  check(any(vapply(firth$attempts, function(z) isTRUE(z$separation), logical(1))) &&
        all(is.finite(fp) & fp > 0 & fp < 1), "separation is explicitly detected; Firth finite")
  retried <- fit_prototype_source(trial, hist, cfg, "test_retry",
                                  faults = list(mle_fit = TRUE))
  check(retried$method == "firth" && length(retried$attempts) == 2L,
        "injected numerical MLE failure uses exactly one retry")
  failed <- caught(fit_prototype_source(trial, hist, cfg, "test_failed",
                        faults = list(mle_fit = TRUE, firth_fit = TRUE)))
  check(inherits(failed, "tsah_numerical_failure"), "exhausted fit retries are statistical failures")
  bad <- trial; bad$X1[1] <- NA_real_
  invalid <- caught(fit_prototype_source(bad, hist, cfg, "test_invalid"))
  check(inherits(invalid, "error") && !inherits(invalid, "tsah_numerical_failure"),
        "invalid data are ordinary errors, not statistical fallback")
  flat_trial <- trial; flat_trial$X1 <- 0L
  flat_hist <- hist; flat_hist$X1 <- 0L
  rank_failure <- caught(fit_prototype_source(flat_trial, flat_hist, cfg, "test_rank"))
  check(inherits(rank_failure, "tsah_numerical_failure"), "rank failure does not drop a covariate")
  ta <- trial[1:2, ]; ha <- hist[1:2, ]; ta$X1 <- ha$X1 <- c(0L, 1L)
  balance <- prototype_balance(ta, ha, c(1, 3), cfg)
  x1 <- balance[balance$covariate == "X1", ]
  check(abs(x1$raw_difference + .25) < 1e-12 && abs(x1$absolute_smd - .5) < 1e-12,
        "descriptive balance uses manuscript unweighted population variances")
  all_empty <- prototype_balance(trial, hist[0, ], numeric(), cfg)
  check(all(is.na(all_empty$absolute_smd)), "empty balance remains descriptive unavailable")
  completed <- dat$trial_candidates[1:70, ]; completed$arm <- c(rep("E", 52L), rep("CC", 18L))
  out <- draw_prototype_outcomes(list(trial = completed), dat$historical, dat$truth, cfg, streams)
  out_same <- draw_prototype_outcomes(list(trial = completed), dat$historical, dat$truth, cfg, streams)
  check(identical(out, out_same) && all(out$trial$Y %in% c(0, 1)),
        "dedicated outcome streams reproduce valid binary outcomes")
  check(!"Y" %in% names(dat$stage1) && identical(old_rng, .Random.seed),
        "outcome generation does not modify Stage 1 or caller RNG")
  audit <- new_prototype_audit(cfg)
  invisible(fit_prototype_source(separated_trial, separated_hist, cfg, "test_audit", audit))
  check(length(audit$events) == 2L &&
        all(vapply(audit$events, function(z) z$event == "source_fit_attempt", logical(1))),
        "both source-fitting attempts are preserved in audit")
  cat("Prototype data/source tests passed:", checks, "checks.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) {
  source("R/common/runtime_support.R")
  source("R/design/design_config.R")
  source("R/simulation/data_generation.R")
  source("R/design/source_ps.R")
  run_prototype_data_source_tests()
}
