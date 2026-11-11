# Contract-only checks for Aim 1 preparation and one-replicate orchestration.
# Every fixture below is constructed deterministically. The executable checks
# trap patient DGPs, predictive draws and bootstrap draws; no clinical replicate
# or complete four-method analysis is executed by this file.

run_aim1_interface_tests <- function() {
  checks <- 0L
  check <- function(ok, label) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Aim 1 interface check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr, pattern = NULL) {
    error <- tryCatch({ force(expr); NULL }, error = identity)
    inherits(error, "error") &&
      (is.null(pattern) || grepl(pattern, conditionMessage(error), ignore.case = TRUE))
  }
  rng_snapshot <- function() list(kind = RNGkind(),
    seed = get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
  caller_rng <- rng_snapshot()
  on.exit({
    do.call(RNGkind, as.list(caller_rng$kind))
    if (is.null(caller_rng$seed)) {
      if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
        rm(".Random.seed", envir = .GlobalEnv)
    } else assign(".Random.seed", caller_rng$seed, envir = .GlobalEnv)
  }, add = TRUE)

  # Replacing named global definitions is deliberate: the public interface has
  # no production fixture hook, while its orchestration still needs fault tests.
  replacements <- list()
  replace <- function(name, value) {
    if (!name %in% names(replacements)) replacements[[name]] <<- list(
      exists = exists(name, .GlobalEnv, inherits = FALSE),
      value = get0(name, .GlobalEnv, inherits = FALSE))
    assign(name, value, envir = .GlobalEnv)
  }
  restore <- function(name) {
    original <- replacements[[name]]
    if (is.null(original)) return(invisible(NULL))
    if (original$exists) assign(name, original$value, envir = .GlobalEnv)
    else if (exists(name, .GlobalEnv, inherits = FALSE)) rm(list = name, envir = .GlobalEnv)
    replacements[[name]] <<- NULL
    invisible(NULL)
  }
  on.exit(for (name in names(replacements)) restore(name), add = TRUE)
  trap <- function(...) stop("forbidden_actual_DGP_prediction_or_bootstrap", call. = FALSE)

  # parallel namespace initialization otherwise chooses a socket port once.
  # An explicit port avoids an unrelated package-startup draw; no socket opens.
  old_port <- Sys.getenv("R_PARALLEL_PORT", unset = NA_character_)
  on.exit(if (is.na(old_port)) Sys.unsetenv("R_PARALLEL_PORT") else
    Sys.setenv(R_PARALLEL_PORT = old_port), add = TRUE)
  Sys.setenv(R_PARALLEL_PORT = "11000")
  invisible(loadNamespace("parallel"))
  traced <- character()
  on.exit(for (name in traced) suppressMessages(untrace(name,
    where = if (name == "sample.int") baseenv() else asNamespace("stats"))), add = TRUE)
  for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta", "sample.int")) {
    where <- if (name == "sample.int") baseenv() else asNamespace("stats")
    if (inherits(get(name, where), "functionWithTrace"))
      stop("Use an untraced R session for Aim 1 interface checks.")
    suppressMessages(trace(name,
      tracer = quote(stop("forbidden_random_draw_in_Aim1_contract_test", call. = FALSE)),
      print = FALSE, where = where))
    traced <- c(traced, name)
  }
  for (name in c("generate_prototype_data", ".prototype_draw_baselines",
    "generate_stage1_cohort", "generate_stage2_baselines", "draw_prototype_outcomes",
    "plan_ec_information", "analyze_stage2", "analyze_locked_stage2",
    "bootstrap_prototype_ate", "simulate_complete_trial")) {
    if (exists(name, .GlobalEnv, inherits = FALSE)) replace(name, trap)
  }

  baseline_fixture <- function(n, prefix) {
    i <- seq_len(n)
    data.frame(id = sprintf("%s_%04d", prefix, i), X1 = as.numeric(i %% 2L),
      X2 = as.numeric((i %/% 2L) %% 2L), X3 = as.numeric((i %/% 3L) %% 2L),
      X4 = -5 + i / 10000, X5 = (i %% 7L) / 20,
      X6 = (i %% 11L) / 30, stringsAsFactors = FALSE)
  }

  output <- tempfile("aim1_interface_contract_")
  on.exit(unlink(output, recursive = TRUE), add = TRUE)
  spec <- list(n_S = 68L, x = 41L, M = 140L, n_H = 230L,
    scenario_ids = "H1", settings = list(stable_lambda050 = list(
      lambda = .50, baseline_profile = "stable")),
    methods = c("support", "matching", "planning_only", "rct_only"),
    R = 1L, B = 100L, B_boot = 100L, master_seed = 20261105L,
    manuscript_commit = "254281e680fd6ee9fa08ff159a92abbe6124d289",
    output_dir = output, M_source = "supplied_debug", kappa = .50,
    rho_min = .10, xi = .50, alpha_star = .05, p0 = .45, p1 = .60)
  original_spec <- serialize(spec, NULL, version = 3L)
  if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
    rm(".Random.seed", envir = .GlobalEnv)
  absent_rng <- rng_snapshot()
  plan <- prepare_aim1_plan(spec)
  check(identical(absent_rng, rng_snapshot()),
    "preparation does not create an absent caller .Random.seed")
  check(!file.exists(output) && identical(original_spec, serialize(spec, NULL, version = 3L)),
    "preparation does not create a run directory or mutate the supplied spec")
  check(identical(names(formals(prepare_aim1_plan)), "spec") &&
    identical(names(formals(run_aim1_replicate)),
      c("plan", "setting_id", "scenario_id", "replicate_id")),
    "public interfaces expose no fixture, analyzer, source or stream override")
  set.seed(71541L)
  seeded_rng <- rng_snapshot()
  repeat_plan <- prepare_aim1_plan(spec)
  check(identical(seeded_rng, rng_snapshot()) && identical(plan, repeat_plan),
    "preparation is deterministic and preserves an existing caller RNG state")
  check(identical(plan$spec$x, 41L) && identical(plan$spec$M, 140L) &&
    identical(plan$spec$M_source, "supplied_debug") &&
    identical(plan$spec$B, 100L) && identical(plan$spec$B_boot, 100L) &&
    setequal(plan$spec$methods, spec$methods),
    "prepared controls retain the supplied debug interpretation and exact budgets")
  check(nrow(plan$tasks) == 1L && length(plan$streams) == 1L &&
    length(plan$source$fingerprints$path) > 0L &&
    all(file.exists(plan$source$fingerprints$path)),
    "one planned replicate has one shared packet and explicit live source binding")
  check(identical(unname(tools::md5sum(plan$source$fingerprints$path)),
    plan$source$fingerprints$md5), "prepared source hashes bind current files")
  scheduled <- plan$streams[[1L]]
  shared_names <- c("stage1_baselines", "historical_baselines", "trial_baselines",
    "planning_prediction", "allocation_initial", "allocation_remaining",
    "trial_outcomes", "historical_outcomes")
  check(setequal(names(scheduled$shared), shared_names) &&
    setequal(names(scheduled$methods), spec$methods),
    "one packet owns eight shared components and four method bootstrap pairs")
  scheduled_states <- c(unname(scheduled$shared),
    unlist(lapply(scheduled$methods, unname), recursive = FALSE))
  valid_state <- function(state) is.integer(state) && length(state) == 7L &&
    state[1L] == 10407L && !all(state[2:4] == 0L) && !all(state[5:7] == 0L)
  check(length(scheduled_states) == 16L &&
    all(vapply(scheduled_states, valid_state, logical(1L))) &&
    !anyDuplicated(vapply(scheduled_states, paste, collapse = ",", character(1L))),
    "all shared and method-specific RNG states are valid and distinct")

  bad_spec <- function(field, value) {
    bad <- spec
    bad[[field]] <- value
    rejects(prepare_aim1_plan(bad))
  }
  check(bad_spec("M", 0L), "M=0 is rejected before generation")
  check(bad_spec("x", 69L), "out-of-range supplied x is rejected")
  check(bad_spec("M_source", "calibrated_mapping"),
    "a supplied debug target cannot claim calibrated provenance")
  check(bad_spec("test_only", FALSE), "formal execution cannot be enabled by a spec flag")
  bad <- spec
  bad$settings[[1L]]$baseline_profile <- "unsupported_covariate_shift"
  check(rejects(prepare_aim1_plan(bad)), "unsupported baseline shift is rejected")
  bad <- spec
  bad$settings[[1L]]$lambda <- 1.1
  check(rejects(prepare_aim1_plan(bad)), "invalid historical mixing is rejected")
  check(bad_spec("methods", c(spec$methods[-1L], "support_replacement")),
    "an unimplemented comparison method is rejected")
  check(bad_spec("manuscript_commit", "unbound_short_reference"),
    "a malformed manuscript source reference is rejected")
  setting_id <- names(spec$settings)[1L]
  altered <- plan
  altered$source$fingerprints$md5[1L] <- strrep("0", 32L)
  check(rejects(run_aim1_replicate(altered, setting_id, "H1", 1L),
    "plan|source|fingerprint|signature|integrity|chang"),
    "changed source binding is rejected by a pre-generation integrity guard")
  altered <- plan
  altered$spec$settings[[1L]]$lambda <- .75
  check(rejects(run_aim1_replicate(altered, setting_id, "H1", 1L),
    "plan|signature|integrity|chang"),
    "changed planning configuration is rejected before generation")
  altered <- plan
  altered$x_source <- "conditioned_on_observed_stage1_Y"
  check(rejects(run_aim1_replicate(altered, setting_id, "H1", 1L),
    "plan|signature|integrity|chang"),
    "supplied fixed x cannot be relabelled as a conditional Stage 1 sample")
  check(rejects(run_aim1_replicate(plan, setting_id, "H1", 2L), "task|replicate"),
    "an unplanned replicate ID cannot allocate a new packet")
  check(!file.exists(output), "invalid prepared plans do not create a replicate directory")

  # A deterministic result fixture checks the scalar exporter without fitting,
  # enrollment simulation or bootstrap. Its recruitment numbers satisfy the
  # planned 20 CC and operational top-up to 30 CC for a target M of 140.
  task <- .aim1_task(plan, setting_id, "H1", 1L)
  config <- .aim1_config(plan, task)
  trial <- baseline_fixture(170L, "unit_T")
  trial$arm <- c(rep("E", 140L), rep("CC", 30L))
  trial$Y <- as.integer(seq_len(nrow(trial)) %% 2L)
  locked <- baseline_fixture(110L, "unit_H")
  critical <- stats::qnorm(1 - config$alpha_star)
  fake_analysis <- list(analysis_branch = "hybrid", analysis_status = "hybrid",
    ci_available = TRUE, phi2 = 1L, estimate = .1234, se = .03,
    ci_lower = .1234 - stats::qnorm(.975) * .03,
    ci_upper = .1234 + stats::qnorm(.975) * .03, ci_level = .95,
    ci90_lower = .1234 - critical * .03, ci90_upper = .1234 + critical * .03,
    p_one_sided = stats::pnorm(.1234 / .03, lower.tail = FALSE),
    ess_final = 110, locked_ids = locked$id, fallback_reason = NA_character_,
    bootstrap = data.frame(branch = rep("hybrid", 100L), valid = TRUE))
  fake_plan <- list(n_cc_plan = 20L, planning_ess = 120, ec_credit = 120,
    status = "available", reason = NULL,
    draws = data.frame(state = rep("weighted_pool", 100L), available = TRUE))
  fake_implementation <- list(n_cc_final = 30L, locked_ec = locked,
    screened_ids = locked$id, ec_eligible = TRUE, lock_status = "available",
    allocation = list(trigger_index = 80L, threshold_e = 70L, threshold_cc = 10L),
    operation = list(n_e = 70L, n_cc = 10L, ess = 110, ec_credit = 110,
      n_cc_req = 30L, n_cc_final = 30L, status = "available"))
  fake_result <- list(plan = fake_plan, implementation = fake_implementation,
    outcomes = list(trial = trial), analysis = fake_analysis)
  row <- aim1_method_record(plan, task, "support", config, fake_result, .25)
  check(nrow(row) == 1L && row$ate == fake_analysis$estimate &&
    abs(row$estimation_error - (fake_analysis$estimate - .15)) < 1e-12 &&
    row$n_e_final == 140L && row$n_cc_final == 30L && row$N2 == 170L,
    "export uses the actual Stage 2 analysis and randomized enrollment")
  check(row$n_cc_plan == 20L && row$n_cc_target_final == 30L &&
    row$topup_occurred && row$topup_count == 10L && row$delta_ess == -10 &&
    row$ess_below_plan && row$checkpoint_index == 80L && row$remaining_cc_at_lock == 20L,
    "operational top-up, ESS loss and remaining CC use observed method quantities")
  check(row$test_only && row$calibration_status == "not_calibrated" &&
    row$validation_status == "not_performed" && !row$data_or_software_error &&
    !row$unresolved && row$ci_available && row$decision_state == "known_positive",
    "a completed debug method retains its evidence and decision labels")

  check(row$ci_level == .95 && row$ci_lower == fake_analysis$ci_lower &&
    row$ci_upper == fake_analysis$ci_upper && row$ci90_lower == fake_analysis$ci90_lower &&
    row$ci90_upper == fake_analysis$ci90_upper && row$ci_covers_truth &&
    row$ci90_covers_truth, "primary and supporting intervals retain their own endpoints and labels")
  between_intervals <- task
  between_intervals$truth$stage2_ate <- mean(c(row$ci90_upper, row$ci_upper))
  coverage_row <- aim1_method_record(plan, between_intervals, "support", config, fake_result, .25)
  check(coverage_row$ci_covers_truth && !coverage_row$ci90_covers_truth,
    "the two coverage flags are evaluated against their respective endpoints")

  no_ci <- fake_result
  no_ci$analysis$analysis_branch <- "cc_only"
  no_ci$analysis$analysis_status <- "no_valid_inference"
  no_ci$analysis$ci_available <- FALSE
  no_ci$analysis$phi2 <- 0L
  for (name in c("se", "ci_lower", "ci_upper", "ci90_lower", "ci90_upper", "p_one_sided", "ess_final"))
    no_ci$analysis[[name]] <- NA_real_
  no_ci$analysis$fallback_reason <- "deterministic_unit_no_valid_bootstrap"
  no_ci$analysis$bootstrap <- data.frame(branch = "cc_only", valid = FALSE)
  no_ci_row <- aim1_method_record(plan, task, "support", config, no_ci, 0)
  check(!no_ci_row$ci_available && no_ci_row$phi2 == 0L &&
    no_ci_row$decision_state == "known_no_valid_inference" &&
    is.na(no_ci_row$final_ec_ess) && no_ci_row$final_fallback_used &&
    is.na(no_ci_row$ci_covers_truth) && is.na(no_ci_row$ci90_covers_truth),
    "terminal statistical inference failure stays explicit with undefined CI/ESS")
  unresolved <- no_ci
  unresolved$analysis$phi2 <- NA_integer_
  check(rejects(aim1_method_record(plan, task, "support", config, unresolved, 0)),
    "an unresolved decision cannot be exported as a completed non-rejection")

  planning_result <- fake_result
  planning_result$implementation$n_cc_final <- 20L
  planning_result$implementation$ess_lock <- 110
  planning_result$implementation$lock_ec_credit <- 110
  planning_result$outcomes$trial <- trial[seq_len(160L), , drop = FALSE]
  planning_row <- aim1_method_record(plan, task, "planning_only", config, planning_result, 0)
  check(planning_row$n_cc_final == planning_row$n_cc_plan &&
    !planning_row$checkpoint_applicable && !planning_row$operational_applicable &&
    is.na(planning_row$checkpoint_index) && is.na(planning_row$ess_op) &&
    is.na(planning_row$delta_ess) && !planning_row$topup_occurred &&
    planning_row$lock_index == 160L && planning_row$lock_stage == "end_recruitment",
    "planning-only has no operational checkpoint and locks after its fixed recruitment")
  rct_result <- no_ci
  rct_result$plan <- NULL
  rct_result$implementation$locked_ec <- locked[FALSE, , drop = FALSE]
  rct_result$analysis$locked_ids <- character()
  rct_trial <- baseline_fixture(280L, "unit_T")
  rct_trial$arm <- rep(c("E", "CC"), each = 140L)
  rct_result$outcomes$trial <- rct_trial
  rct_row <- aim1_method_record(plan, task, "rct_only", config, rct_result, 0)
  check(rct_row$n_e_final == 140L && rct_row$n_cc_final == 140L &&
    rct_row$saved_n_vs_rct == 0L && rct_row$n_locked_ec == 0L &&
    !rct_row$planning_applicable && !rct_row$topup_applicable &&
    is.na(rct_row$planning_ess) && is.na(rct_row$ess_op) &&
    is.na(rct_row$final_ec_ess) && !rct_row$final_fallback_used,
    "RCT comparison keeps inapplicable EC quantities distinct from measured zeros")

  # Fixed per-ID potential-outcome uniforms allow a direct pairing check. The
  # changed-arm rows deliberately have different potential outcomes; reusing a
  # single realized Y by patient ID alone would fail this fixture.
  candidates <- baseline_fixture(280L, "unit_T")
  history <- baseline_fixture(230L, "unit_H")
  history$hist_component <- "trial_aligned"
  bank_trial <- candidates
  bank_trial$p_E <- rep(.70, nrow(candidates))
  bank_trial$p_CC <- rep(.30, nrow(candidates))
  bank_trial$u_E <- rep(c(.80, .10), length.out = nrow(candidates))
  bank_trial$u_CC <- rep(c(.10, .80), length.out = nrow(candidates))
  bank_trial$Y_E <- as.integer(bank_trial$u_E < bank_trial$p_E)
  bank_trial$Y_CC <- as.integer(bank_trial$u_CC < bank_trial$p_CC)
  bank_history <- history
  bank_history$p <- .45
  bank_history$u <- rep(c(.20, .80), length.out = nrow(history))
  bank_history$Y <- as.integer(bank_history$u < bank_history$p)
  bank <- list(trial = bank_trial, historical = bank_history,
    policy = "independent_uniforms_by_patient_ID_and_arm_shared_across_methods")
  bank$signature <- .target_rule_md5(bank)
  bank_bytes <- serialize(bank, NULL, version = 3L)
  baseline_im <- function(method, arms, n_lock = 110L) {
    enrolled <- candidates[seq_along(arms), , drop = FALSE]
    enrolled$arm <- arms
    list(method = method, trial = enrolled,
      locked_ec = history[seq_len(n_lock), , drop = FALSE])
  }
  implementations <- list(
    support = baseline_im("support", c(rep("E", 140L), rep("CC", 30L))),
    matching = baseline_im("matching", c(rep("CC", 30L), rep("E", 140L))),
    planning_only = baseline_im("planning_only", c(rep("E", 140L), rep("CC", 20L))),
    rct_only = baseline_im("rct_only", rep(c("E", "CC"), each = 140L), 0L))
  apply_in_order <- function(order) {
    out <- lapply(order, function(method) aim1_apply_outcomes(implementations[[method]], bank, config))
    names(out) <- order
    out[spec$methods]
  }
  forward <- apply_in_order(spec$methods)
  reverse <- apply_in_order(rev(spec$methods))
  check(identical(forward, reverse) && identical(bank_bytes, serialize(bank, NULL, version = 3L)),
    "method order cannot change the shared outcome bank or a method's outcomes")
  for (method in spec$methods) {
    observed <- forward[[method]]$trial
    reference <- match(observed$id, bank$trial$id)
    expected <- ifelse(observed$arm == "E", bank$trial$Y_E[reference], bank$trial$Y_CC[reference])
    check(identical(observed$Y, as.integer(expected)),
      paste(method, "looks up the potential outcome by both ID and assigned arm"))
    check(identical(observed$id, implementations[[method]]$trial$id) &&
      identical(observed$arm, implementations[[method]]$trial$arm),
      paste(method, "keeps enrolled order and assignments after locks"))
  }
  check(identical(forward$support$trial$Y[seq_len(140L)],
      forward$rct_only$trial$Y[seq_len(140L)]) &&
    all(forward$support$trial$Y[seq_len(30L)] != forward$matching$trial$Y[seq_len(30L)]),
    "same-ID/same-arm outcomes agree while changed arms use their separate potential outcomes")
  check(identical(forward$support$historical, forward$matching$historical) &&
    identical(forward$support$historical, forward$planning_only$historical) &&
    nrow(forward$rct_only$historical) == 0L,
    "three EC methods share historical outcomes and RCT sees no historical outcomes")
  changed_im <- implementations$support
  changed_im$trial$X5[1L] <- changed_im$trial$X5[1L] + 1
  check(rejects(aim1_apply_outcomes(changed_im, bank, config)),
    "a patient ID cannot be attached to changed baseline covariates")

  # Exercise the public failure boundary with real outcome application and
  # method dispatch, but deterministic packet/conduct providers and an analyzer
  # that throws before fitting or bootstrap. This is a software-failure contract,
  # not another completed four-method replicate.
  calls <- c(packet = 0L, conduct = 0L, outcome_bank = 0L,
    analyzer = 0L, bootstrap = 0L)
  packet_fixture <- list(config = config,
    data = list(stage1 = baseline_fixture(68L, "unit_S1"), historical = history,
      trial_candidates = candidates, truth = task$truth),
    streams = scheduled, support_plan = fake_plan, matching_plan = fake_plan,
    initial_labels = c(rep("E", 140L), rep("CC", 20L)), shared_audit_events = list())
  for (method in names(implementations)) {
    implementations[[method]]$operation <- list(
      n_cc_final = as.integer(sum(implementations[[method]]$trial$arm == "CC")))
    implementations[[method]]$ec_eligible <- method != "rct_only"
  }
  replace(".aim1_build_packet", function(plan, task) {
    calls[["packet"]] <<- calls[["packet"]] + 1L
    packet_fixture
  })
  replace(".aim1_conduct_all", function(packet, plan, task) {
    calls[["conduct"]] <<- calls[["conduct"]] + 1L
    stopifnot(is.null(packet$outcome_bank),
      all(vapply(implementations, function(im) !"Y" %in% names(im$trial), logical(1L))))
    list(implementations = implementations,
      audits = setNames(lapply(spec$methods, function(method) new_prototype_audit(config)),
        spec$methods), timings = setNames(rep(0, 4L), spec$methods))
  })
  replace("aim1_make_outcome_bank", function(data, truth, config, streams) {
    calls[["outcome_bank"]] <<- calls[["outcome_bank"]] + 1L
    stopifnot(calls[["conduct"]] == 1L, identical(data, packet_fixture$data))
    bank
  })
  analyzer_input <- NULL
  replace("analyze_locked_stage2", function(trial, locked_ec, locked_ids, M,
                                            config, streams, ...) {
    calls[["analyzer"]] <<- calls[["analyzer"]] + 1L
    analyzer_input <<- list(trial = trial, locked_ec = locked_ec,
      locked_ids = locked_ids, M = M)
    stop("unit_analyzer_fault_marker", call. = FALSE)
  })
  replace("bootstrap_prototype_ate", function(...) {
    calls[["bootstrap"]] <<- calls[["bootstrap"]] + 1L
    trap()
  })
  fault <- tryCatch(run_aim1_replicate(plan, setting_id, "H1", 1L), error = identity)
  check(inherits(fault, "error") &&
    grepl("unit_analyzer_fault_marker", conditionMessage(fault), fixed = TRUE),
    "the original analyzer software error is propagated")
  check(identical(unname(calls), c(1L, 1L, 1L, 1L, 0L)) &&
    nrow(analyzer_input$trial) == 170L && analyzer_input$M == 140L &&
    !any(analyzer_input$trial$id %in% packet_fixture$data$stage1$id) &&
    identical(analyzer_input$locked_ids, implementations$support$locked_ec$id),
    "one mock packet reaches one analyzer after all locks with Stage 1 excluded and zero bootstrap calls")
  run_root <- file.path(plan$spec$output_dir, task$task_id)
  failure_path <- file.path(run_root, "failure.rds")
  check(file.exists(failure_path), "a software error writes an exact recovery snapshot")
  failure <- readRDS(failure_path)
  check(failure$run_status == "execution_error" && failure$stage == "final_analysis" &&
    failure$method == "support" && !failure$statistical_decision_assigned &&
    identical(failure$error, "unit_analyzer_fault_marker") &&
    identical(failure$completed_context$packet$outcome_bank, bank) &&
    setequal(names(failure$completed_context$conduct$implementations), spec$methods) &&
    length(failure$completed_context$completed_methods) == 0L &&
    length(failure$completed_context$method_results) == 0L,
    "failure retains shared context and all locks without inventing a completed statistical decision")
  check(!file.exists(file.path(run_root, "method_records.csv")) &&
    !file.exists(file.path(run_root, "replicate.rds")) &&
    !file.exists(file.path(run_root, "methods", "support", "result.rds")),
    "an analyzer exception produces no normal completed method or replicate record")
  status <- jsonlite::read_json(file.path(run_root, "run_status.json"), simplifyVector = TRUE)
  method_status <- utils::read.csv(file.path(run_root, "method_status.csv"),
    stringsAsFactors = FALSE)
  check(status$status == "execution_error" && !status$statistical_decision_assigned &&
    method_status$status[method_status$method == "support"] == "failed" &&
    all(method_status$status[method_status$method != "support"] == "conduct_completed"),
    "durable statuses distinguish failed analysis from completed baseline conduct")

  # Create a clearly labelled synthetic completed-output sentinel. Refusing its
  # directory must happen before the mocked packet builder, without overwrites.
  duplicate_spec <- spec
  duplicate_spec$output_dir <- file.path(output, "duplicate_completed_contract")
  duplicate_plan <- prepare_aim1_plan(duplicate_spec)
  duplicate_root <- file.path(duplicate_plan$spec$output_dir, task$task_id)
  dir.create(duplicate_root, recursive = TRUE)
  sentinel <- list(run_status = "completed", test_only = TRUE,
    provenance = "synthetic_completed_output_for_duplicate_guard_only")
  sentinel_path <- file.path(duplicate_root, "replicate.rds")
  saveRDS(sentinel, sentinel_path)
  sentinel_status <- file.path(duplicate_root, "run_status.json")
  jsonlite::write_json(list(status = "completed", test_only = TRUE,
    provenance = sentinel$provenance), sentinel_status, auto_unbox = TRUE)
  sentinel_files <- c(sentinel_path, sentinel_status)
  sentinel_hash <- unname(tools::md5sum(sentinel_files))
  calls_before_duplicate <- calls
  duplicate <- tryCatch(run_aim1_replicate(duplicate_plan, setting_id, "H1", 1L),
    error = identity)
  check(inherits(duplicate, "error") &&
    grepl("exist|overwrite|new", conditionMessage(duplicate), ignore.case = TRUE) &&
    identical(calls_before_duplicate, calls),
    "an existing completed task is refused before any new mock packet or analyzer call")
  check(identical(sentinel_hash, unname(tools::md5sum(sentinel_files))) &&
    identical(readRDS(sentinel_path), sentinel),
    "duplicate refusal preserves the original completed audit bytes")

  check(identical(seeded_rng, rng_snapshot()), "all contract checks preserve the seeded caller RNG")
  cat("Aim 1 interface checks passed:", checks,
    "; mock packets:", calls[["packet"]], "; mock analyzer faults:", calls[["analyzer"]],
    "; actual clinical/DGP/prediction/bootstrap executions: 0.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) {
  local_library <- "results/package_smoke/20261103_local01/library"
  if (dir.exists(local_library)) .libPaths(unique(c(normalizePath(local_library), .libPaths())))
  source("R/load_aim1.R")
  run_aim1_interface_tests()
}
