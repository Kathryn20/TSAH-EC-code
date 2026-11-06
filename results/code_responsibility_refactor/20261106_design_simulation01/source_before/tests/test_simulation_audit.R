# Finite serialization/path/recovery fixtures only. No DGP or simulation loop.
source("R/load_simulation.R")

run_simulation_audit_tests <- function() {
  checks <- 0L
  check <- function(...) { stopifnot(...); checks <<- checks + 1L }
  expected_error <- function(expr) {
    value <- tryCatch(force(expr), error = function(e) e)
    check(inherits(value, "error"))
    invisible(value)
  }
  tmp <- tempfile("complete-audit-fixtures-")
  dir.create(tmp)
  on.exit({
    # Remove our aliases themselves before recursive cleanup; never traverse
    # any historical target, including on platforms with different semantics.
    for (candidate in list.files(tmp, full.names = TRUE)) {
      link <- Sys.readlink(candidate)
      if (!is.na(link) && nzchar(link)) unlink(candidate)
    }
    unlink(tmp, recursive = TRUE)
  }, add = TRUE)
  commit <- "386214537f8dac33967dbc7576053ab533f0e262"
  # Genuine deterministic planning artifacts/specs are required even when the
  # writer test supplies constructed data rather than running a random trial.
  stopping_rule <- freeze_target_map(build_design_target_map(3L, 0L, 3L,
    c(1, 1), c(9, 11), 1, .10, .35, c(2L, 4L)), commit,
    "unit-only-audit-serialization-M0-rule-not-calibrated")
  stopping_scenario <- prepare_simulation_scenario("H1", n_H = 0L)
  make_stopping <- function(path = "stage1_futility") {
    y <- if (path == "stage1_early_positive") rep(1L, 3L) else {
      if (path == "continuation_M0") c(1L, 0L, 0L) else rep(0L, 3L)
    }
    stage1 <- data.frame(id = paste0("S1_", 1:3), X1 = c(0, 1, 0),
      X2 = c(0, 1, 1), X3 = c(1, 0, 1), X4 = c(-5, -4.9, -5.1),
      X5 = c(0, .1, -.1), X6 = c(.1, -.2, 0),
      response_probability = rep(.6, 3L), Y = y, stringsAsFactors = FALSE)
    gate <- stage1_gate(sum(y), 3L, 0L, 3L)
    target <- if (gate$is_continuation) query_target_size(stopping_rule, sum(y),
      stopping_rule$config, commit) else NULL
    record <- list(path = path, n_s = 3L, x = sum(y),
      M = if (path == "continuation_M0") 0L else NA_integer_,
      n_e = 0L, n_cc = 0L, n_cc_plan = NA_integer_, n_cc_final = 0L,
      n_new = 3L, n_locked_ec = 0L, phi2 = NA_integer_,
      phi_pos = as.integer(path == "stage1_early_positive"),
      ess_plan = NA_real_, ess_op = NA_real_, ess_final = NA_real_,
      ec_eligible = FALSE, analysis_status = "not_run", ci_available = FALSE,
      decision_status = "known", test_only = TRUE,
      stage2_started = FALSE, stage1_positive = as.integer(gate$early_positive),
      stage2_positive = 0L,
      target_status = if (is.null(target)) "not_queried" else target$status,
      rule_id = stopping_rule$rule_id, manuscript_commit = commit)
    list(run_type = "single_complete_trial_debug", run_status = "completed",
      design_spec = list(planning_config = stopping_rule$config, manuscript_commit = commit,
        kappa = .5, rho_min = .1, alpha_star = .05, xi = .5,
        source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE),
      scenario_spec = stopping_scenario,
      run_spec = list(seed = 17L, B = 2L, B_boot = 2L,
        mode = "single_complete_trial_debug", test_only = TRUE,
        fixture_qualification = "unit serialization only; not a random trial"),
      target_rule = stopping_rule, streams = make_prototype_streams(17L),
      data = list(stage1 = stage1, historical = NULL, trial_candidates = NULL,
                  truth = stopping_scenario$truth), gate = gate, target = target,
      plan = NULL, implementation = NULL, outcomes = NULL, analysis = NULL,
      record = record, audit = list(config = list(test_only = TRUE),
        events = list(list(stage = "stage1", event = "unit_fixture"))),
      timings = c(stage1 = .001), test_mode = TRUE)
  }
  check_manifest <- function(packet) {
    manifest <- utils::read.csv(packet$manifest, stringsAsFactors = FALSE)
    files <- file.path(packet$path, manifest$file)
    check(!"artifact_manifest.csv" %in% manifest$file,
          "README.md" %in% manifest$file, all(file.exists(files)),
          identical(unname(tools::md5sum(files)), manifest$md5),
          identical(as.numeric(file.info(files)$size), as.numeric(manifest$bytes)))
    manifest
  }

  early <- make_stopping()
  original_bytes <- serialize(early, NULL, version = 3L)
  set.seed(581L)
  original_rng <- .Random.seed
  packet <- write_complete_trial_audit(early, file.path(tmp, "early"))
  check(identical(serialize(early, NULL, version = 3L), original_bytes),
        identical(.Random.seed, original_rng))
  manifest <- check_manifest(packet)
  stored <- readRDS(packet$replicate)
  record <- jsonlite::fromJSON(packet$record, simplifyVector = FALSE)
  stages <- jsonlite::fromJSON(packet$stage_status)
  check(identical(stored$record, early$record), identical(stored$data$stage1, early$data$stage1),
        identical(stored$streams, early$streams), is.null(record$phi2),
        is.null(record$ess_plan), is.null(record$ess_op), is.null(record$ess_final),
        record$n_new == 3L, all(stages$status == "not_run"))
  check(!file.exists(file.path(packet$path, "final_weights.csv")),
        !file.exists(file.path(packet$path, "bootstrap_draws.csv")),
        !file.exists(file.path(packet$path, "allocation.json")),
        file.exists(file.path(packet$path, "target_rule.rds")),
        file.exists(file.path(packet$path, "target_search_traces.json")))
  expected_error(write_complete_trial_audit(early, packet$path))
  check_manifest(packet)
  existing_empty <- file.path(tmp, "already_exists_empty")
  dir.create(existing_empty)
  expected_error(write_complete_trial_audit(early, existing_empty))

  positive <- make_stopping("stage1_early_positive")
  ppacket <- write_complete_trial_audit(positive, file.path(tmp, "early_positive"))
  check(readRDS(ppacket$replicate)$record$phi_pos == 1L)
  mzero <- make_stopping("continuation_M0")
  zpacket <- write_complete_trial_audit(mzero, file.path(tmp, "continuation_zero"))
  zstages <- jsonlite::fromJSON(zpacket$stage_status)
  check(readRDS(zpacket$replicate)$record$M == 0L,
        zstages$status[zstages$stage == "target_lookup"] == "available",
        all(zstages$status[zstages$stage != "target_lookup"] == "not_run"))

  # Invalid completed records are rejected before creating an output directory.
  fake_zero <- early
  fake_zero$record$ess_plan <- 0
  bad_path <- file.path(tmp, "must_not_exist")
  expected_error(write_complete_trial_audit(fake_zero, bad_path))
  check(!dir.exists(bad_path))
  fake_unknown <- early
  fake_unknown$record$decision_status <- "unresolved"
  expected_error(write_complete_trial_audit(fake_unknown, file.path(tmp, "unknown")))
  fake_joint <- early
  fake_joint$data$stage1$Y[1L] <- 1L
  expected_error(write_complete_trial_audit(fake_joint, file.path(tmp, "bad_joint")))
  fake_covariates <- early
  fake_covariates$data$stage1$X6 <- NULL
  expected_error(write_complete_trial_audit(fake_covariates, file.path(tmp, "bad_baseline")))

  # Protect all named historical directories, even before a leaf is created.
  for (name in .complete_audit_protected_names) {
    expected_error(write_complete_trial_audit(early, file.path(tmp, name, "new_leaf")))
  }
  alias <- file.path(tmp, "history_alias")
  history <- normalizePath("results/fixed_input_prototype", mustWork = TRUE)
  if (isTRUE(file.symlink(history, alias))) {
    expected_error(write_complete_trial_audit(early, file.path(alias, "never_create_here")))
    check(!dir.exists(file.path(alias, "never_create_here")))
  }
  direct_alias <- file.path(tmp, "existing_packet_alias")
  if (isTRUE(file.symlink(packet$path, direct_alias))) {
    expected_error(write_complete_trial_audit(early, direct_alias))
  }

  # Full packet uses an already stored fixed-input result as a SERIALIZATION
  # fixture only. The added Stage 1 outcomes are explicitly synthetic and are
  # never presented as a joint-DGP simulation result or conditional q estimate.
  old <- readRDS("results/fixed_input_prototype/seed_20261026/replicate.rds")
  full <- early
  # eta=0 makes all declared M52 paths eligible. This is explicitly a tiny
  # nonmanuscript serialization fixture, not a recomputed/selected old design.
  full$target_rule <- freeze_target_map(build_design_target_map(old$config$n_S,
    old$config$r_L, old$config$r_U, c(1, 1), c(9, 11), 0, .10, .35,
    old$config$M), commit, "unit-only-historical-data-serialization-M52-not-calibrated")
  full$design_spec <- list(planning_config = full$target_rule$config,
    manuscript_commit = commit, kappa = old$config$kappa, rho_min = old$config$rho_min,
    alpha_star = old$config$alpha_star, xi = old$config$xi,
    source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE,
    final_review_provider = function(ids) list(eligible = TRUE, reviewed_ids = ids))
  full$scenario_spec <- prepare_simulation_scenario("H1", n_H = old$config$n_H,
    lambda = old$config$lambda, beta_X = old$config$beta_X)
  full$run_spec <- list(seed = old$config$seed, B = old$config$B,
    B_boot = old$config$B_boot, mode = "single_complete_trial_debug", test_only = TRUE,
    fixture_qualification = "unit serialization of saved outcomes; no random trial executed")
  full$streams <- old$streams
  full$data <- old$data
  full$data$stage1$response_probability <- rep(.6, old$config$n_S)
  full$data$stage1$Y <- c(rep(1L, old$config$x), rep(0L, old$config$n_S - old$config$x))
  full$gate <- stage1_gate(old$config$x, old$config$n_S, old$config$r_L, old$config$r_U)
  full$target <- query_target_size(full$target_rule, old$config$x,
    full$design_spec$planning_config, commit)
  full$plan <- old$plan
  full$implementation <- old$implementation
  full$outcomes <- old$outcomes
  full$analysis <- old$analysis
  full$audit <- old$audit
  full$timings <- old$timings
  full$record <- list(path = "stage2_completed", n_s = old$config$n_S,
    x = old$config$x, M = old$config$M, n_e = sum(old$outcomes$trial$arm == "E"),
    n_cc = sum(old$outcomes$trial$arm == "CC"), n_cc_plan = old$plan$n_cc_plan,
    n_cc_final = old$implementation$operation$n_cc_final,
    n_new = old$config$n_S + nrow(old$outcomes$trial),
    n_locked_ec = nrow(old$implementation$locked_ec), phi2 = old$analysis$phi2,
    phi_pos = old$analysis$phi2, ess_plan = old$plan$planning_ess,
    ess_op = old$implementation$operation$ess, ess_final = old$analysis$ess_final,
    ec_eligible = old$implementation$ec_eligible,
    analysis_status = old$analysis$analysis_status, ci_available = old$analysis$ci_available,
    decision_status = "known", test_only = TRUE, stage2_started = TRUE,
    stage1_positive = 0L, stage2_positive = old$analysis$phi2,
    target_status = full$target$status, rule_id = full$target_rule$rule_id,
    manuscript_commit = commit)
  full_packet <- write_complete_trial_audit(full, file.path(tmp, "full_serialization_fixture"))
  full_manifest <- check_manifest(full_packet)
  check(all(c("allocation.json", "locked_ec_ids.csv", "planning_draws.csv",
              "final_weights.csv", "bootstrap_draws.csv", "bootstrap_indices.json") %in%
            full_manifest$file))
  reloaded <- readRDS(full_packet$replicate)
  check(identical(reloaded$record, full$record),
        identical(reloaded$outcomes$trial, full$outcomes$trial),
        identical(reloaded$analysis$bootstrap_indices, full$analysis$bootstrap_indices),
        identical(reloaded$target_rule, full$target_rule))
  jspec <- jsonlite::fromJSON(file.path(full_packet$path, "design_spec.json"))
  check(jspec$final_review_provider$object_type == "function")
  incomplete <- full
  incomplete$outcomes$trial <- incomplete$outcomes$trial[-1L, , drop = FALSE]
  expected_error(write_complete_trial_audit(incomplete, file.path(tmp, "incomplete_actual_data")))
  wrong_analysis <- full
  wrong_analysis$analysis$phi2 <- 1L - wrong_analysis$record$phi2
  expected_error(write_complete_trial_audit(wrong_analysis, file.path(tmp, "wrong_analysis")))

  # Same-sample execution failures are checkpoints, never statistical outcomes.
  original_error <- simpleError("ORIGINAL_ENGINEERING_FAILURE")
  failure_path <- save_complete_trial_failure(original_error,
    list(stage = "ec_planning", data = early$data), early$design_spec,
    early$scenario_spec, early$run_spec, early$target_rule, early$streams,
    early$audit, early$timings, file.path(tmp, "failures"))
  failure <- readRDS(failure_path)
  check(failure$run_status == "execution_error",
        failure$decision_status == "not_assigned_execution_error",
        !"phi2" %in% names(failure), !"phi_pos" %in% names(failure),
        failure$error$message == conditionMessage(original_error),
        identical(failure$streams, early$streams),
        identical(failure$completed_context$data, early$data))
  failure_again <- save_complete_trial_failure(original_error, list(), early$design_spec,
    early$scenario_spec, early$run_spec, early$target_rule, early$streams,
    early$audit, early$timings, file.path(tmp, "failures"))
  check(!identical(failure_path, failure_again), file.exists(failure_path), file.exists(failure_again))
  initial_failure <- save_complete_trial_failure(original_error,
    list(stage = "initialization", data = list(stage1 = NULL, truth = NULL)),
    NULL, NULL, NULL, NULL, NULL, NULL, numeric(), file.path(tmp, "initial_failures"))
  initial <- readRDS(initial_failure)
  check(initial$run_status == "execution_error", is.null(initial$streams),
        is.null(initial$completed_context$data$truth), !"phi_pos" %in% names(initial))
  save_failure <- NULL
  withCallingHandlers({
    save_failure <- save_complete_trial_failure(original_error, list(), early$design_spec,
      early$scenario_spec, early$run_spec, early$target_rule, early$streams,
      early$audit, early$timings, file.path(tmp, "prototype_delivery", "forbidden"))
  }, message = function(m) invokeRestart("muffleMessage"))
  check(is.null(save_failure), conditionMessage(original_error) == "ORIGINAL_ENGINEERING_FAILURE")
  check_manifest(packet)
  check(identical(.Random.seed, original_rng))
  cat("Complete-trial audit tests passed:", checks, "checks.\n")
  invisible(checks)
}

run_simulation_audit_tests()
