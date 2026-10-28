# Complete-trial branch/contract tests. A genuine tiny PreP mapping is used for
# branch fixtures; neither these fixtures nor the single-candidate M140 debug
# builder constitute candidate screening, calibration or validation.
run_complete_trial_tests <- function() {
  checks <- 0L
  check <- function(ok, label) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Complete-trial check failed: ", label, call. = FALSE)
  }
  ordinary_error <- function(expr) {
    value <- suppressMessages(tryCatch({ force(expr); NULL }, error = identity))
    inherits(value, "error") && !inherits(value, "tsah_numerical_failure")
  }
  replace_function <- function(name, replacement, expr) {
    saved <- get(name, envir = .GlobalEnv, inherits = FALSE)
    on.exit(assign(name, saved, envir = .GlobalEnv), add = TRUE)
    assign(name, replacement, envir = .GlobalEnv)
    eval(substitute(expr), envir = parent.frame())
  }
  failure_dir <- tempfile("tsah-complete-trial-unit-failures-")
  on.exit(unlink(failure_dir, recursive = TRUE), add = TRUE)
  commit <- "386214537f8dac33967dbc7576053ab533f0e262"

  # The real debug builder evaluates all 16 paths at one candidate (140), before
  # any trial data or x exists. No full sample-size/threshold search is run.
  set.seed(8126)
  old_seed <- .Random.seed; old_kind <- RNGkind()
  debug <- build_complete_trial_debug_inputs(B = 3L, B_boot = 3L)
  check(identical(old_seed, .Random.seed) && identical(old_kind, RNGkind()),
        "debug rule construction does not consume trial random numbers")
  check(identical(debug$target_rule$config$candidates, 140L) &&
          identical(debug$target_rule$mapping$x, 29:44) &&
          length(debug$target_rule$path_results) == 16L,
        "debug rule is one genuine candidate across all current continuation paths")
  check(all(vapply(debug$target_rule$path_results, function(path) {
    nrow(path$grid) == 1L && path$grid$m == 140L &&
      is.finite(path$grid$PreP) && path$grid$PreP >= 0 && path$grid$PreP <= 1
  }, logical(1))), "every M140 path stores its genuine computed predictive probability")
  check(isTRUE(validate_frozen_target_map(debug$target_rule,
    debug$design_spec$planning_config, commit)), "debug frozen source/config binding")
  check(debug$target_rule$calibration_status == "not_calibrated" &&
          is.na(debug$target_rule$admissible) &&
          grepl("test-only", debug$target_rule$rule_id) &&
          isTRUE(debug$design_spec$test_only) && isTRUE(debug$run_spec$test_only) &&
          identical(debug$qualification, "test_only_single_candidate_not_calibrated"),
        "single-candidate construction never claims a selected calibrated design")
  check(!"x" %in% names(debug$run_spec) && !"M" %in% names(debug$run_spec) &&
          !"stage1_fixture" %in% names(debug$run_spec),
        "debug run specification supplies no observed x or per-path M override")
  check(ordinary_error(build_complete_trial_debug_inputs(seed = NA_real_)) &&
          ordinary_error(build_complete_trial_debug_inputs(B = 0L)) &&
          ordinary_error(build_complete_trial_debug_inputs(B_boot = 1L)) &&
          ordinary_error(build_complete_trial_debug_inputs(scenario_id = "other")),
        "invalid debug controls/scenario IDs are rejected")

  # Tiny formula fixture: x=2 has no eligible M; x=3 qualifies at candidate 8.
  # All predictive probabilities come from the real design planning function.
  raw <- build_design_target_map(5L, 1L, 4L, c(1, 1), c(9, 11),
                                  .80, .10, .35, 8L)
  rule <- freeze_target_map(raw, commit,
    rule_id = "unit-only-genuine-small-PreP-rule-not-calibrated")
  check(identical(rule$mapping$x, 2:3) &&
          identical(rule$mapping$M, c(0L, 8L)),
        "small genuine mapping contains both M0 and positive-target paths")
  design <- list(planning_config = rule$config, manuscript_commit = commit,
    kappa = .50, rho_min = .25, alpha_star = .05, xi = .50,
    cc_cap_rule = "M", source_model = "six_main_effects", test_only = TRUE,
    not_calibrated = TRUE)
  scenario <- prepare_simulation_scenario("H1")
  run <- list(seed = 20261026L, B = 3L, B_boot = 3L,
    mode = "single_complete_trial_debug", test_only = TRUE, not_calibrated = TRUE)
  fixture <- function(x) {
    i <- seq_len(5L)
    data.frame(id = paste0("S1_fixture_", i),
      X1 = as.numeric(i %% 2 == 0), X2 = as.numeric(i %% 3 == 0),
      X3 = as.numeric(i %% 2 == 1), X4 = -5 + .1 * sin(i),
      X5 = .25 * cos(.7 * i), X6 = .25 * sin(.37 * i),
      Y = c(rep(1L, x), rep(0L, 5L - x)), stringsAsFactors = FALSE)
  }
  invoke <- function(x, run_spec = run, ...) simulate_complete_trial(rule,
    design, scenario, run_spec, failure_dir = failure_dir, test_mode = TRUE,
    stage1_fixture = fixture(x), ...)

  # Early gate paths never query a target, generate Stage 2, or run ATE analysis.
  calls <- 0L
  fail_query <- function(...) { calls <<- calls + 1L; stop("unexpected target query") }
  futile <- replace_function("query_target_size", fail_query, invoke(1L))
  positive <- replace_function("query_target_size", fail_query, invoke(4L))
  check(calls == 0L, "neither Stage 1 stopping path queries M")
  check(futile$record$path == "stage1_futility" &&
          futile$record$x == 1L && futile$record$phi_pos == 0L &&
          is.na(futile$record$phi2) && is.na(futile$record$M),
        "futility path has a known negative program decision and no Stage 2 result")
  check(positive$record$path == "stage1_early_positive" &&
          positive$record$x == 4L && positive$record$phi_pos == 1L &&
          is.na(positive$record$phi2) && is.na(positive$record$M),
        "early-positive path is distinct from a comparative ATE rejection")
  for (value in list(futile, positive)) {
    check(value$record$n_s == 5L && value$record$n_new == 5L &&
            value$record$n_e == 0L && value$record$n_cc == 0L &&
            !value$record$stage2_started, "early stops enroll only Stage 1")
    check(is.null(value$target) && is.null(value$plan) &&
            is.null(value$implementation) && is.null(value$outcomes) &&
            is.null(value$analysis) && is.null(value$data$historical) &&
            is.null(value$data$trial_candidates),
          "early stop does not fabricate or execute later stages")
    check(is.na(value$record$ess_plan) && is.na(value$record$ess_op) &&
            is.na(value$record$ess_final) && is.na(value$record$estimate) &&
            value$record$analysis_status == "not_run" && !value$record$ci_available,
          "not-run ESS/inference is unavailable rather than zero")
  }

  query <- get("query_target_size", envir = .GlobalEnv)
  query_x <- integer()
  spy_query <- function(rule, x, expected_config, expected_manuscript_commit) {
    query_x <<- c(query_x, as.integer(x))
    query(rule, x, expected_config, expected_manuscript_commit)
  }
  zero <- replace_function("query_target_size", spy_query, invoke(2L))
  check(identical(query_x, 2L) && zero$record$path == "continuation_M0" &&
          zero$target$M == 0L && !zero$target$stage2_should_start,
        "continuation M0 is obtained by querying the frozen mapping")
  check(zero$record$M == 0L && zero$record$phi_pos == 0L &&
          is.na(zero$record$phi2) && zero$record$n_new == 5L &&
          !zero$record$stage2_started && is.null(zero$plan) &&
          is.null(zero$analysis) && is.null(zero$data$historical),
        "M0 has no Stage 2 recruitment, analysis or false phi2=0 test result")
  check(is.na(zero$record$ess_plan) && is.na(zero$record$ess_op) &&
          is.na(zero$record$ess_final), "M0 retains not-run ESS as NA")

  # Capture the exact cohort delivered to planning: the original generated/
  # fixture baselines must be reused, not redrawn by the fixed-input prototype.
  planning_baselines <- NULL
  planner <- get("plan_ec_information", envir = .GlobalEnv)
  spy_planner <- function(stage1, historical, config, stream, audit = NULL,
                          faults = list()) {
    planning_baselines <<- stage1
    planner(stage1, historical, config, stream, audit, faults)
  }
  query_x <- integer()
  full <- replace_function("query_target_size", spy_query,
    replace_function("plan_ec_information", spy_planner, invoke(3L)))
  expected <- query_target_size(rule, 3L, design$planning_config, commit)
  check(identical(query_x, 3L) && full$target$M == expected$M &&
          full$record$M == expected$M && expected$PreP_at_M >= rule$config$theta_U,
        "positive target comes from actual x and the real frozen lookup")
  check(full$record$path == "stage2_completed" && full$record$stage2_started &&
          full$run_status == "completed", "the positive-M path executes Stage 2")
  check(identical(planning_baselines,
                  full$data$stage1[c("id", paste0("X", 1:6))]) &&
          !"Y" %in% names(planning_baselines),
        "the exact Stage 1 X/IDs reach planning without Stage 1 responses")
  check(full$record$n_new == full$record$n_s + full$record$n_e + full$record$n_cc &&
          full$record$n_e == full$target$M &&
          full$record$n_cc == full$implementation$operation$n_cc_final,
        "new enrollment counts actual randomized patients and Stage 1 once")
  check(full$record$phi_pos == full$record$phi2 &&
          full$record$phi2 %in% 0:1 && full$record$decision_status == "known",
        "completed comparative path has one known phi2/positive indicator")
  # Record extraction must reject invalid decisions before any integer coercion.
  record_context <- full[c("gate", "target", "analysis", "data", "outcomes",
                           "plan", "implementation")]
  record_context$stage1_fixture_used <- TRUE
  for (bad_phi2 in list(1.5, "1", NA_real_)) {
    bad_context <- record_context
    bad_context$analysis$phi2 <- bad_phi2
    check(ordinary_error(complete_trial_record(bad_context, design, scenario,
      run, rule, test_mode = TRUE)),
      "invalid raw phi2 cannot be truncated/coerced into a valid decision")
  }
  check(!any(full$data$stage1$id %in% full$outcomes$trial$id) &&
          !any(full$data$stage1$id %in% full$implementation$locked_ec$id),
        "Stage 1 patients never enter final randomized/EC analysis data")
  trial <- full$outcomes$trial
  if (full$analysis$analysis_status == "hybrid") {
    weights <- full$analysis$weights
    at <- match(weights$id, full$outcomes$historical$id)
    point <- mix_prototype_ate(trial$Y[trial$arm == "E"], trial$Y[trial$arm == "CC"],
      full$outcomes$historical$Y[at], weights$weight, design$rho_min)$estimate
  } else {
    point <- mean(trial$Y[trial$arm == "E"]) - mean(trial$Y[trial$arm == "CC"])
  }
  check(isTRUE(all.equal(full$analysis$estimate, point, tolerance = 1e-12)),
        "final point estimate uses Stage 2 E/CC and locked EC outcomes only")
  for (value in list(futile, positive, zero, full)) {
    check(isTRUE(value$record$test_only) &&
            value$record$calibration_status == "not_calibrated" &&
            value$record$validation_status == "not_performed" &&
            value$record$stage1_generation == "test_fixture_not_a_random_trial",
          "test fixtures and uncalibrated target status remain explicit on every path")
  }
  check(length(unique(vapply(list(futile,positive,zero,full),
    function(z) z$record$path, character(1)))) == 4L, "all four trial paths are distinct")

  # More bootstrap resamples cannot redraw the upstream trial or recruitment.
  changed_run <- run; changed_run$B_boot <- 4L
  more_boot <- invoke(3L, run_spec = changed_run)
  check(identical(full$data, more_boot$data) &&
          identical(full$target, more_boot$target) &&
          identical(full$plan$draws, more_boot$plan$draws) &&
          identical(full$implementation$allocation, more_boot$implementation$allocation) &&
          identical(full$implementation$locked_ec, more_boot$implementation$locked_ec) &&
          identical(full$outcomes, more_boot$outcomes),
        "bootstrap budget changes leave all upstream data and design decisions unchanged")
  permuted <- fixture(3L); permuted$Y <- rev(permuted$Y)
  permuted_result <- simulate_complete_trial(rule, design, scenario, run,
    failure_dir = failure_dir, test_mode = TRUE, stage1_fixture = permuted)
  check(identical(full$target, permuted_result$target) &&
          identical(full$plan$draws, permuted_result$plan$draws) &&
          identical(full$outcomes, permuted_result$outcomes) &&
          isTRUE(all.equal(full$analysis$estimate, permuted_result$analysis$estimate)),
        "permuting Stage 1 responses at fixed x/X does not alter Stage 2 or its ATE")

  # The non-fixture entry really generates joint data, then derives x=sum(Y).
  set.seed(8926); before_normal <- .Random.seed; kind_normal <- RNGkind()
  normal <- simulate_complete_trial(rule, design, scenario, run,
                                     failure_dir = failure_dir)
  check(normal$record$x == sum(normal$data$stage1$Y) &&
          normal$record$stage1_generation == "conditional_Bernoulli_given_generated_baselines" &&
          !normal$test_mode, "normal complete trial derives x from jointly generated X/Y")
  check(identical(before_normal, .Random.seed) && identical(kind_normal, RNGkind()),
        "normal single-trial simulation restores the caller RNG")
  # Timings intentionally differ, so compare scientific objects rather than
  # accepting equality of elapsed-time logs as a reproducibility requirement.
  repeat_normal <- simulate_complete_trial(rule, design, scenario, run,
                                            failure_dir = failure_dir)
  check(identical(normal$data, repeat_normal$data) &&
          identical(normal$gate, repeat_normal$gate) &&
          identical(normal$target, repeat_normal$target) &&
          identical(normal$record, repeat_normal$record),
        "same seed reproduces the joint trial and deterministic trial record")

  # Source/config errors stop rather than being assigned statistical outcomes.
  wrong_design <- design; wrong_design$manuscript_commit <- strrep("b", 40L)
  check(ordinary_error(simulate_complete_trial(rule, wrong_design, scenario, run,
    failure_dir = failure_dir)), "wrong expected manuscript source is rejected")
  wrong_design <- design; wrong_design$planning_config$control_prior <- c(1, 1)
  check(ordinary_error(simulate_complete_trial(rule, wrong_design, scenario, run,
    failure_dir = failure_dir)), "wrong expected planning prior is rejected")
  changed_rule <- rule; changed_rule$mapping$M[2] <- 0L
  check(ordinary_error(simulate_complete_trial(changed_rule, design, scenario, run,
    failure_dir = failure_dir)), "modified frozen mapping is rejected")
  wrong_scenario <- scenario; wrong_scenario$truth$betaT <- wrong_scenario$truth$betaT + .1
  check(ordinary_error(simulate_complete_trial(rule, design, wrong_scenario, run,
    failure_dir = failure_dir)), "tampered DGP truth cannot pass scenario validation")
  check(ordinary_error(simulate_complete_trial(rule, design, scenario, run,
    failure_dir = failure_dir, stage1_fixture = fixture(3L))),
    "normal simulation cannot receive a forced Stage 1 count fixture")
  check(ordinary_error(simulate_complete_trial(rule, design, scenario, run,
    failure_dir = failure_dir, fault_controls = list(complete_trial_programming_error = TRUE))),
    "normal simulation cannot receive fault-injection controls")
  bad_fixture <- fixture(3L)[-1L,]
  check(ordinary_error(simulate_complete_trial(rule, design, scenario, run,
    failure_dir = failure_dir, test_mode = TRUE, stage1_fixture = bad_fixture)),
    "Stage 1 fixture length must equal the frozen n_S")
  bad_fixture <- fixture(3L); bad_fixture$response_probability <- 0
  check(ordinary_error(simulate_complete_trial(rule, design, scenario, run,
    failure_dir = failure_dir, test_mode = TRUE, stage1_fixture = bad_fixture)),
    "fixture probabilities cannot contradict the scenario outcome model")

  failed <- suppressMessages(tryCatch(simulate_complete_trial(rule, design, scenario, run,
    failure_dir = failure_dir, test_mode = TRUE,
    fault_controls = list(complete_trial_programming_error = TRUE)), error = identity))
  check(inherits(failed, "error") && !inherits(failed, "tsah_numerical_failure") &&
          grepl("programming defect", conditionMessage(failed)),
        "software defect is rethrown rather than turned into phi_pos=0")
  snapshots <- list.files(failure_dir, pattern = "\\.rds$", recursive = TRUE,
                           full.names = TRUE)
  check(length(snapshots) > 0L, "engineering failures retain same-seed recovery evidence")
  saved <- lapply(snapshots, readRDS)
  injected <- Filter(function(snapshot) {
    is.list(snapshot$error) &&
      grepl("Injected complete-trial programming defect", snapshot$error$message,
            fixed = TRUE)
  }, saved)
  check(length(injected) == 1L, "the injected engineering defect has its own recovery packet")
  saved_defect <- injected[[1L]]
  check(saved_defect$run_status == "execution_error" &&
          saved_defect$decision_status == "not_assigned_execution_error" &&
          saved_defect$run_spec$seed == run$seed &&
          nrow(saved_defect$completed_context$data$stage1) == 5L &&
          is.null(saved_defect$completed_context$gate) &&
          is.null(saved_defect$completed_context$analysis) &&
          inherits(saved_defect$original_condition, "error"),
        "failure audit preserves the original joint sample and assigns no statistical decision")
  cat("Complete-trial tests passed:", checks, "checks.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) {
  source("R/load_simulation.R")
  run_complete_trial_tests()
}
