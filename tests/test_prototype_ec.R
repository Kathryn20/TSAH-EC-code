# Focused base-R tests for the EC forecast and baseline-only Stage 2 trajectory.
# These are component/branch checks, not a repeated operating-characteristic run.
source("R/common/runtime_support.R")
source("R/design/design_config.R")
source("R/simulation/data_generation.R")
source("R/design/source_ps.R")
source("R/design/design_recruitment.R")
source("R/design/ec_information.R")
source("R/simulation/stage2_implementation.R")

local({
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("EC prototype check failed: ", label, call. = FALSE)
  }
  ordinary_error <- function(expr) {
    ans <- tryCatch({ force(expr); NULL }, error = identity)
    inherits(ans, "error") && !inherits(ans, "tsah_numerical_failure")
  }
  # Historical x=30/M=52 regression fixture, not the current working design.
  cfg <- prototype_config(n_S = 49L, x = 30L, M = 52L, B = 5L, B_boot = 5L)
  streams <- make_prototype_streams(cfg$seed)
  data <- generate_prototype_data(cfg, streams)

  # The support pool has no one-to-one or M-size cap and uses both conditions.
  ix <- prototype_support_indices(c(0, 1), c(-.1, 0, .25, .5, .75, 1, 1.1), .5)
  check(identical(ix, 2:6), "support range, radius and more retained IDs than references")
  check(identical(prototype_support_indices(c(0, 1), c(.5), .1), integer()),
        "within range alone is insufficient")
  check(isTRUE(all.equal(prototype_support_radius(c(0, 2), c(1, 3), "test"),
                         .2 * sqrt(2))), "pooled within-group SD")

  ds <- data.frame(ess = c(0, 0, 10), available = rep(TRUE, 3))
  qcfg <- cfg; qcfg$B <- 3L
  check(prototype_summarize_ess(ds, qcfg) == 0,
        "genuine empty predictive draws remain in the median")
  ds$available[2] <- FALSE; ds$ess[2] <- NA_real_
  err <- tryCatch(prototype_summarize_ess(ds, qcfg), error = identity)
  check(inherits(err, "tsah_numerical_failure"),
        "unavailable predictive ESS is not dropped or called empty")

  set.seed(7321)
  seed_before <- .Random.seed
  kind_before <- RNGkind()
  audit <- new_prototype_audit(cfg)
  plan <- plan_ec_information(data$stage1, data$historical, cfg,
                              streams$planning_prediction, audit)
  check(identical(seed_before, .Random.seed) && identical(kind_before, RNGkind()),
        "planning restores caller RNG state and kind")
  check(nrow(plan$draws) == cfg$B && all(plan$draws$available),
        "every requested normal predictive draw is recorded")
  check(plan$planning_ess == as.numeric(quantile(plan$draws$ess, cfg$xi,
                                                type = 7, names = FALSE)),
        "planning ESS is the all-draw quantile")
  check(plan$n_cc_plan == max(ceiling(cfg$rho_min * cfg$M),
                              ceiling(cfg$M - plan$planning_ess)),
        "initial CC target follows the manuscript equation")
  check(all(plan$draws$ess <= plan$draws$n_ec_unique + 1e-9),
        "ESS never exceeds the unique EC pool size")

  # Reproduce one joint predictive draw independently from the fitted scores.
  z <- prototype_source_scores(plan$fit, data$stage1)$logit
  first <- with_prototype_rng(streams$planning_prediction, {
    sigma2 <- (length(z) - 1) * var(z) / rchisq(1, length(z) - 1)
    mu <- rnorm(1, mean(z), sqrt(sigma2 / length(z)))
    reference <- rnorm(cfg$M, mu, sqrt(sigma2))
    c(sigma2 = sigma2, mu = mu, lower = min(reference), upper = max(reference))
  })
  check(isTRUE(all.equal(unname(first),
                        unname(unlist(plan$draws[1, c("sigma2", "mu", "lower", "upper")])))),
        "one shared posterior mu/sigma2 produces all M reference scores")

  blinded <- data
  blinded$stage1$Y <- rep(c(0L, 1L), length.out = nrow(blinded$stage1))
  blinded$historical$Y <- rep(1L, nrow(blinded$historical))
  blinded$trial_candidates$Y <- rep(0L, nrow(blinded$trial_candidates))
  plan_blind <- plan_ec_information(blinded$stage1, blinded$historical, cfg,
                                    streams$planning_prediction)
  check(identical(plan$draws, plan_blind$draws) &&
          identical(plan$draw_ids, plan_blind$draw_ids) &&
          plan$n_cc_plan == plan_blind$n_cc_plan,
        "changing outcomes has no effect on EC forecasting")

  imp <- implement_stage2(data, plan, cfg, streams, audit)
  imp_blind <- implement_stage2(blinded, plan_blind, cfg, streams)
  check(identical(seed_before, .Random.seed) && identical(kind_before, RNGkind()),
        "operational conduct restores caller RNG")
  check(!"Y" %in% names(imp$trial) && !"Y" %in% names(imp$locked_ec),
        "operational outputs contain no endpoint values")
  check(identical(imp$trial, imp_blind$trial) &&
          identical(imp$locked_ec, imp_blind$locked_ec) &&
          identical(imp$operation$ess, imp_blind$operation$ess),
        "changing supplied outcomes has no effect on lock/recruitment")
  a <- imp$allocation
  e <- cumsum(a$initial == "E"); cc <- cumsum(a$initial == "CC")
  hit <- which(e >= a$threshold_e & cc >= a$threshold_cc)[1]
  check(identical(a$trigger_index, hit), "first simultaneous arm-specific trigger")
  check(identical(a$initial_used, head(a$full, hit)),
        "already randomized assignments stay unchanged")
  check(sum(imp$trial$arm == "E") == cfg$M &&
          sum(imp$trial$arm == "CC") == imp$operation$n_cc_final,
        "final allocation meets exact remaining quotas")
  check(imp$operation$n_cc_final >= plan$n_cc_plan &&
          imp$operation$n_cc_final >= imp$operation$n_cc &&
          imp$operation$n_cc_final <= cfg$n_cc_cap,
        "CC top-up is one-way, preserves accrued patients, and respects cap")
  check(identical(imp$locked_ec$id, imp$operation$screened_ids) &&
          !anyDuplicated(imp$locked_ec$id),
        "locked membership equals the unique screened pool")
  events <- vapply(audit$events, `[[`, character(1), "event")
  check(which(events == "ec_locked") < which(events == "enrollment_completed"),
        "EC lock is recorded before recruitment completion")

  # A true empty historical source is a valid path, not a numerical failure.
  empty <- data$historical[FALSE, , drop = FALSE]
  no_plan <- plan_ec_information(data$stage1, empty, cfg, streams$planning_prediction)
  check(no_plan$status == "empty_history" && no_plan$planning_ess == 0 &&
          no_plan$n_cc_plan == cfg$M && nrow(no_plan$draws) == 0L,
        "empty-history planning skips predictive draws and credits zero")
  no_data <- data; no_data$historical <- empty
  no_imp <- implement_stage2(no_data, no_plan, cfg, streams)
  check(no_imp$operation$status == "empty_history" &&
          no_imp$operation$ess == 0 && !no_imp$ec_eligible &&
          sum(no_imp$trial$arm == "CC") == cfg$M,
        "empty-history implementation is a completed randomized-only path")

  prediction_failed <- plan_ec_information(data$stage1, data$historical, cfg,
    streams$planning_prediction, faults = list(planning_prediction = TRUE))
  check(prediction_failed$status == "numerical_fallback" &&
          is.na(prediction_failed$planning_ess) && prediction_failed$ec_credit == 0 &&
          prediction_failed$n_cc_plan == cfg$M,
        "prediction failure retains unavailable ESS but deterministic full CC commitment")
  weights_failed <- plan_ec_information(data$stage1, data$historical, cfg,
    streams$planning_prediction, faults = list(planning_weights = TRUE))
  check(is.na(weights_failed$planning_ess) &&
          any(weights_failed$draws$state == "unavailable") &&
          any(lengths(weights_failed$draw_ids) > 0L),
        "failed weighted draws retain known screened IDs and remain unavailable")
  fit_failed <- plan_ec_information(data$stage1, data$historical, cfg,
    streams$planning_prediction,
    faults = list(planning = list(mle_fit = TRUE, firth_fit = TRUE)))
  check(fit_failed$status == "numerical_fallback" &&
          fit_failed$n_cc_plan == cfg$M && is.na(fit_failed$planning_ess),
        "exhausted planning fit retry takes deterministic recruitment fallback")

  op_failed <- implement_stage2(data, plan, cfg, streams,
    faults = list(operational = list(mle_fit = TRUE, firth_fit = TRUE)))
  check(op_failed$operation$status == "numerical_fallback" &&
          is.na(op_failed$operation$ess) && op_failed$operation$ec_credit == 0 &&
          !op_failed$ec_eligible && op_failed$operation$n_cc_final == cfg$M &&
          sum(op_failed$trial$arm == "CC") == cfg$M,
        "operational fit failure locks out EC and tops up to cap")
  rejected <- implement_stage2(data, plan, cfg, streams,
                               faults = list(operational_review = TRUE))
  check(rejected$operation$status == "review_rejected" &&
          !rejected$ec_eligible && length(rejected$locked_ec$id) > 0L &&
          identical(rejected$locked_ec$id, rejected$operation$screened_ids) &&
          rejected$operation$n_cc_final == cfg$M,
        "review rejection preserves screened/locked IDs and reasons")
  op_weights_failed <- implement_stage2(data, plan, cfg, streams,
                                        faults = list(operational_weights = TRUE))
  check(op_weights_failed$operation$status == "numerical_fallback" &&
          op_weights_failed$operation$screening_available &&
          length(op_weights_failed$locked_ec$id) > 0L && !op_weights_failed$ec_eligible,
        "weight failure after screening preserves IDs but permanently locks out EC")
  initial_full <- plan; initial_full$n_cc_plan <- cfg$M
  no_decrease <- implement_stage2(data, initial_full, cfg, streams)
  check(no_decrease$operation$n_cc_final == cfg$M,
        "better observed EC information cannot reduce the initial CC commitment")

  corrupt <- data$stage1; corrupt$X5[1] <- NA_real_
  check(ordinary_error(plan_ec_information(corrupt, data$historical, cfg,
                                           streams$planning_prediction)),
        "invalid data stop as engineering errors rather than recruitment fallback")
  duplicate <- data$historical; duplicate$id[2] <- duplicate$id[1]
  check(ordinary_error(plan_ec_information(data$stage1, duplicate, cfg,
                                           streams$planning_prediction)),
        "duplicate patient IDs are rejected at the pool boundary")
  overlap <- data$historical; overlap$id[1] <- data$stage1$id[1]
  check(ordinary_error(plan_ec_information(data$stage1, overlap, cfg,
                                           streams$planning_prediction)),
        "Stage 1 and historical patients cannot share a patient ID")
  bad_availability <- data.frame(ess = c(0, 0, 10), available = c(1, 1, 1))
  check(ordinary_error(prototype_summarize_ess(bad_availability, qcfg)),
        "availability status must be logical rather than numeric shorthand")
  cat("EC prototype component checks passed:", checks, "\n")
})
