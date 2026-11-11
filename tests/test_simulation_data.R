# Finite DGP/stream/config fixtures only. No outer simulation or target-grid run.
# Run from repository root: /opt/homebrew/bin/Rscript tests/test_simulation_data.R
run_simulation_data_tests <- function() {
  checks <- 0L
  check <- function(ok, description) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Simulation-data test failed: ", description, call. = FALSE)
  }
  caught <- function(expr) tryCatch({ force(expr); NULL }, error = identity)
  rejects <- function(expr) {
    error <- caught(expr)
    inherits(error, "error") && !inherits(error, "tsah_numerical_failure")
  }
  old_kind <- RNGkind()
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) old_seed <- get(".Random.seed", envir = .GlobalEnv)
  on.exit({
    do.call(RNGkind, as.list(old_kind))
    if (had_seed) assign(".Random.seed", old_seed, envir = .GlobalEnv)
    else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  RNGkind("Mersenne-Twister", "Inversion", "Rejection")
  set.seed(7123L)
  caller_kind <- RNGkind()
  caller_seed <- .Random.seed

  streams <- make_complete_trial_streams(20261026L)
  legacy <- make_prototype_streams(20261026L)
  check(identical(streams[names(legacy)], legacy), "the existing ten streams are exactly preserved")
  check(length(streams) == 11L && names(streams)[11L] == "stage1_outcomes" &&
        identical(streams[[11L]], parallel::nextRNGStream(legacy[[10L]])),
        "the eleventh stream is precisely the successor of the tenth")
  check(identical(RNGkind(), caller_kind) && identical(.Random.seed, caller_seed),
        "both factories restore caller kind and state")
  check(identical(streams, make_complete_trial_streams(20261026L)), "stream factory is deterministic")
  for (bad in list(0, -1, 1.5, NA_real_, Inf, "2", TRUE, 2+0i)) {
    check(rejects(make_complete_trial_streams(bad)), "bad seed is an ordinary input error")
  }

  h1 <- prepare_simulation_scenario()
  h0 <- prepare_simulation_scenario("H0")
  check(isTRUE(validate_simulation_scenario(h1)) && isTRUE(validate_simulation_scenario(h0)),
        "both stable reference scenarios validate")
  check(identical(h1, prepare_simulation_scenario()), "scenario coefficients and signature are deterministic")
  check(max(abs(h1$truth$achieved - c(.45, .60))) < 1e-9 &&
        abs(h1$truth$tau - .15) < 1e-12 && h1$truth$betaT > 0,
        "H1 has the target marginal risks and ATE")
  check(max(abs(h0$truth$achieved - c(.45, .45))) < 1e-9 && h0$truth$betaT == 0 &&
        h0$truth$p1 == .45 && h0$p1 == .60 && h0$truth$tau == 0,
        "H0 actual E risk is .45 while p1 retains the reference alternative")
  check(identical(h0$truth$beta0, h1$truth$beta0) && identical(h0$beta_X, h1$beta_X),
        "control coefficients are common to H0/H1")
  check(identical(h1$scenario_id, "H1") && identical(h0$scenario_id, "H0") &&
        identical(h1$design_calibration_status, "not_performed"),
        "scenario labels never certify design calibration")
  for (args in list(list(scenario = "sensitivity"), list(n_H = -1), list(lambda = 1.01),
                   list(p0 = 0), list(p1 = NA_real_), list(beta_X = 1:5),
                   list(beta_X = c(1:5, Inf)), list(beta_X = rep(1+0i, 6)))) {
    check(rejects(do.call(prepare_simulation_scenario, args)), "invalid scenario argument is an ordinary error")
  }
  changed <- h1; changed$lambda <- .4
  check(rejects(validate_simulation_scenario(changed)), "changed scenario parameter invalidates its signature")
  changed <- h1; changed$truth$betaT <- changed$truth$betaT + .01
  check(rejects(validate_simulation_scenario(changed)), "changed truth invalidates its signature")
  changed <- h1; changed$truth$p1 <- .7
  check(rejects(validate_simulation_scenario(changed)), "truth risk disagreement is rejected")
  changed <- h1; changed$baseline_profile <- "unstable"
  check(rejects(validate_simulation_scenario(changed)), "unsupported baseline profile is rejected")
  changed <- h1; names(changed)[names(changed) == "truth"] <- "truth_note"
  check(rejects(validate_simulation_scenario(changed)), "truth_note never partially matches truth")

  cohort <- generate_stage1_cohort(68L, h1, streams)
  expected_baselines <- with_prototype_rng(streams$stage1_baselines,
    .prototype_draw_baselines(68L, "S1"))
  expected_probability <- stats::plogis(h1$truth$beta0 + h1$truth$betaT +
    drop(as.matrix(expected_baselines[paste0("X", 1:6)]) %*% h1$beta_X))
  expected_y <- with_prototype_rng(streams$stage1_outcomes,
    stats::rbinom(68L, 1L, expected_probability))
  check(identical(cohort[names(expected_baselines)], expected_baselines),
        "Stage 1 uses the existing baseline stream and trial covariate law")
  check(identical(cohort$response_probability, expected_probability) &&
        length(unique(cohort$response_probability)) > 1L,
        "individual response probabilities depend on the actual covariates")
  check(identical(cohort$Y, expected_y), "conditional Bernoulli Y reproduces from the new stream")
  check(identical(names(cohort), c("id", paste0("X", 1:6), "response_probability", "Y")) &&
        nrow(cohort) == 68L && all(cohort$Y %in% c(0, 1)),
        "cohort exposes joint X/Y without a forced response-count field")
  check(identical(cohort, generate_stage1_cohort(68L, h1, streams)), "same streams reproduce the joint cohort")
  h0_cohort <- generate_stage1_cohort(68L, h0, streams)
  check(identical(h0_cohort[paste0("X", 1:6)], cohort[paste0("X", 1:6)]) &&
        max(abs(h0_cohort$response_probability -
          stats::plogis(h0$truth$beta0 + drop(as.matrix(cohort[paste0("X", 1:6)]) %*% h0$beta_X)))) < 1e-15,
        "H0 generates treated responses using fixed null coefficients")
  next_streams <- make_complete_trial_streams(20261027L)
  h1_before <- h1
  invisible(generate_stage1_cohort(68L, h1, next_streams))
  check(identical(h1, h1_before), "replicates cannot alter scenario truth")

  bases_5 <- generate_stage2_baselines(5L, h1, streams)
  bases_7 <- generate_stage2_baselines(7L, h1, streams)
  check(identical(names(bases_5), c("historical", "trial_candidates")) &&
        h1$n_H == 300L && nrow(bases_5$historical) == h1$n_H && nrow(bases_7$historical) == h1$n_H,
        "historical pool size is fixed independently of M")
  check(identical(bases_5$historical, bases_7$historical), "same historical stream is independent of M")
  check(nrow(bases_5$trial_candidates) == 10L && nrow(bases_7$trial_candidates) == 14L &&
        !any(c("Y", "arm") %in% names(bases_5$trial_candidates)) &&
        !"Y" %in% names(bases_5$historical),
        "2M candidates are baseline capacity, not actual enrollment/outcomes")
  expected_historical <- with_prototype_rng(streams$historical_baselines, {
    shifted <- stats::rbinom(h1$n_H, 1L, .5) == 1L
    frame <- .prototype_draw_baselines(h1$n_H, "H", shifted)
    frame$hist_component <- ifelse(shifted, "shifted", "trial_aligned")
    frame
  })
  check(identical(bases_5$historical, expected_historical), "history follows the specified six-variable mixture")
  aligned <- prepare_simulation_scenario(n_H = 4L, lambda = 1)
  shifted <- prepare_simulation_scenario(n_H = 4L, lambda = 0)
  check(all(generate_stage2_baselines(1L, aligned, streams)$historical$hist_component == "trial_aligned") &&
        all(generate_stage2_baselines(1L, shifted, streams)$historical$hist_component == "shifted"),
        "mixture endpoints use the declared component")
  empty_h <- prepare_simulation_scenario(n_H = 0L)
  check(nrow(generate_stage2_baselines(1L, empty_h, streams)$historical) == 0L,
        "zero historical capacity is explicit and supported")
  # Prove that no replicate function recalibrates outcome coefficients.
  saved_calibrator <- calibrate_prototype_truth
  assign("calibrate_prototype_truth", function(...) stop("unexpected per-replicate calibration"),
         envir = .GlobalEnv)
  calibration_check <- tryCatch({
    generate_stage1_cohort(68L, h1, streams)
    generate_stage2_baselines(5L, h1, streams)
    TRUE
  }, error = function(e) FALSE)
  assign("calibrate_prototype_truth", saved_calibrator, envir = .GlobalEnv)
  check(calibration_check, "replicate generation reuses scenario-level truth without recalibration")

  planning <- list(n_S = 68L, r_L = 28L, r_U = 45L,
    experimental_prior = c(1, 1), control_prior = c(9, 11),
    eta = .93, theta_L = .10, theta_U = .35, candidates = 140:200)
  design <- list(planning_config = planning,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    kappa = .5, rho_min = .1, alpha_star = .05, xi = .5,
    source_model = "six_main_effects", cc_cap_rule = "M")
  run <- list(seed = 20261026L, B = 2L, B_boot = 3L,
              mode = "single_complete_trial_debug", test_only = TRUE)
  old_config <- prototype_config()
  config <- make_stage2_compat_config(design, h1, run, x = 41L, M = 140L)
  check(config$n_S == 68L && config$r_L == 28L && config$r_U == 45L &&
        config$x == 41L && config$M == 140L && config$n_cc_cap == 140L,
        "compatibility config takes current bounds and explicit x/M")
  check(config$n_H == h1$n_H && config$lambda == h1$lambda &&
        identical(config$beta_X, h1$beta_X) && config$p0 == .45 && config$p1 == .60 &&
        identical(config$planning_config, .target_planning_config(planning)),
        "all DGP and planning values are explicitly replaced")
  check(identical(config$manuscript_commit, design$manuscript_commit) &&
        identical(config$simulation_scenario_signature, h1$scenario_signature) &&
        config$B == 2L && config$B_boot == 3L && config$seed == run$seed &&
        config$kappa == .5 && config$rho_min == .1 && config$xi == .5 && config$alpha_star == .05,
        "compatibility binds provenance and explicit operational/run controls")
  check(config$test_only && identical(config$target_status, "not_calibrated") &&
        identical(config$run_type, "single_complete_trial_debug"),
        "compatibility output is explicitly debug-only and uncalibrated")
  null_config <- make_stage2_compat_config(design, h0, run, 41L, 140L)
  check(null_config$scenario == "H0" && null_config$p1 == .60 && h0$truth$p1 == .45,
        "H0 adapter keeps reference p1 while the truth supplies actual null risk")
  check(identical(prototype_config(), old_config) && old_config$n_S == 49L && old_config$x == 30L && old_config$M == 52L,
        "legacy fixed-input config remains unchanged")

  bad_streams <- streams; bad_streams$stage1_outcomes <- NULL
  check(rejects(generate_stage1_cohort(68L, h1, bad_streams)), "missing Stage 1 outcome stream is an ordinary error")
  bad_streams <- streams; names(bad_streams)[11L] <- "stage1_outcomes_note"
  check(rejects(generate_stage1_cohort(68L, h1, bad_streams)), "stream names require exact matching")
  bad_streams <- streams; bad_streams$stage1_outcomes[1L] <- 0L
  check(rejects(generate_stage1_cohort(68L, h1, bad_streams)), "invalid stream state is an ordinary error")
  for (n in list(0, -1, NA_real_, 1.5, "68")) {
    check(rejects(generate_stage1_cohort(n, h1, streams)), "invalid Stage 1 count is rejected")
  }
  for (m in list(0, -1, NA_real_, 1.5, "140", .Machine$integer.max)) {
    check(rejects(generate_stage2_baselines(m, h1, streams)), "invalid candidate-capacity count is rejected")
  }
  check(rejects(make_stage2_compat_config(design, h1, run, 28L, 140L)) &&
        rejects(make_stage2_compat_config(design, h1, run, 45L, 140L)) &&
        rejects(make_stage2_compat_config(design, h1, run, 41L, 139L)),
        "adapter rejects noncontinuation x and undeclared M")
  changed <- design; changed$source_model <- "oracle"
  check(rejects(make_stage2_compat_config(changed, h1, run, 41L, 140L)), "unsupported source-model change is rejected")
  changed <- design; changed$cc_cap_rule <- "2M"
  check(rejects(make_stage2_compat_config(changed, h1, run, 41L, 140L)), "unsupported cap change is rejected")
  changed <- design; changed$manuscript_commit <- "3862145"
  check(rejects(make_stage2_compat_config(changed, h1, run, 41L, 140L)), "adapter requires full source version")
  changed <- design; names(changed)[1L] <- "planning_config_note"
  check(rejects(make_stage2_compat_config(changed, h1, run, 41L, 140L)), "planning config cannot be supplied by partial name")
  changed <- run; changed$mode <- "calibration"
  check(rejects(make_stage2_compat_config(design, h1, changed, 41L, 140L)), "calibration mode is not silently enabled")
  changed <- run; changed$test_only <- FALSE
  check(rejects(make_stage2_compat_config(design, h1, changed, 41L, 140L)), "production claim is rejected")
  changed <- run; names(changed)[1L] <- "seed_note"
  check(rejects(make_stage2_compat_config(design, h1, changed, 41L, 140L)), "seed_note cannot partially match seed")
  changed <- run; changed$B_boot <- 1L
  check(rejects(make_stage2_compat_config(design, h1, changed, 41L, 140L)), "invalid bootstrap budget is an ordinary error")

  audit <- new_prototype_audit(config)
  invisible(generate_stage1_cohort(68L, h1, streams, audit))
  invisible(generate_stage2_baselines(5L, h1, streams, audit))
  check(length(audit$events) == 2L &&
        audit$events[[1L]]$event == "joint_stage1_cohort_generated" &&
        audit$events[[2L]]$event == "baseline_capacity_generated" &&
        isFALSE(audit$events[[2L]]$details$outcomes_generated),
        "audit distinguishes joint Stage 1 generation from baseline-only Stage 2 capacity")
  check(identical(RNGkind(), caller_kind) && identical(.Random.seed, caller_seed),
        "successful generation and validation errors preserve caller RNG exactly")
  rm(".Random.seed", envir = .GlobalEnv)
  invisible(make_complete_trial_streams(7L))
  invisible(generate_stage1_cohort(2L, h1, streams))
  invisible(generate_stage2_baselines(1L, h1, streams))
  check(!exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE),
        "caller without a seed remains without a seed")
  assign(".Random.seed", caller_seed, envir = .GlobalEnv)
  message("Simulation-data tests passed: ", checks, " checks.")
  invisible(checks)
}

if (sys.nframe() == 0L) {
  source("R/design/planning_helpers.R")
  source("R/design/target_size_planning.R")
  source("R/common/runtime_support.R")
  source("R/design/design_config.R")
  source("R/design/design_stage1.R")
  source("R/design/design_target_size.R")
  source("R/simulation/data_generation.R")
  source("R/simulation/simulation_data.R")
  run_simulation_data_tests()
}
