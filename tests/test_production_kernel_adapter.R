# Deterministic P1 adapter contracts. The real validator, preparer, dispatcher,
# writer and resume logic are used, but the trial kernel is mocked with saved
# scientific objects. No patient generation, prediction, bootstrap, formal
# calibration or formal validation runs. This is NOT formal search evidence.
source("R/load_calibration.R", local = FALSE)

run_production_kernel_adapter_tests <- function(output_dir) {
  if (!is.character(output_dir) || length(output_dir) != 1L ||
      dir.exists(output_dir) || file.exists(output_dir)) stop("Use a NEW unit-test directory.")
  dir.create(output_dir, recursive = TRUE)
  checks <- 0L; calls <- 0L; fail_kernel <- FALSE; captured <- NULL
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("P1 adapter check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr, label) {
    error <- tryCatch({ force(expr); NULL }, error = identity)
    check(inherits(error, "error"), label)
    invisible(error)
  }
  require_prototype_dependencies()
  old_port <- Sys.getenv("R_PARALLEL_PORT", unset = NA_character_)
  Sys.setenv(R_PARALLEL_PORT = "11000")
  on.exit(if (is.na(old_port)) Sys.unsetenv("R_PARALLEL_PORT") else
    Sys.setenv(R_PARALLEL_PORT = old_port), add = TRUE)
  invisible(loadNamespace("parallel"))
  seed_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  kind_before <- RNGkind()
  traced <- character()
  on.exit(for (name in traced) suppressMessages(untrace(name,
    where = if (name == "sample.int") baseenv() else asNamespace("stats"))), add = TRUE)
  for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta", "sample.int")) {
    where <- if (name == "sample.int") baseenv() else asNamespace("stats")
    if (inherits(get(name, where), "functionWithTrace")) stop("Use an untraced R process.")
    suppressMessages(trace(name, tracer = quote(stop("Unit adapter contracts forbid random draws.")),
      print = FALSE, where = where))
    traced <- c(traced, name)
  }
  path <- "results/complete_trial_debug/seed_20261026/replicate.rds"
  saved <- readRDS(path); original_hash <- unname(tools::md5sum(path))
  original_bytes <- serialize(saved, NULL, version = 3L)
  rule <- saved$target_rule; scenario <- saved$scenario_spec; streams <- saved$streams
  reservoir <- .simulation_replay_baselines(saved)
  outer <- saved$design_spec; outer$test_only <- FALSE
  outer_before <- serialize(outer, NULL, version = 3L)
  run <- list(seed = 20261026L, B = 50L, B_boot = 100L,
    mode = "single_complete_trial_debug", test_only = TRUE, not_calibrated = TRUE)
  check(isTRUE(saved$record$stage2_started) && saved$record$x == 44L,
        "fixed old active packet provides scientific objects, not generated patients")
  rejects(validate_complete_trial_inputs(rule, outer, scenario, run),
    "strict debug validator still rejects non-test-only design")
  kernel_design <- .production_kernel_design(outer, FALSE)
  check(isTRUE(kernel_design$test_only) && identical(outer$test_only, FALSE),
        "local metadata adaptation preserves formal-shaped outer flag")
  check(identical(kernel_design[setdiff(names(kernel_design), "test_only")],
        outer[setdiff(names(outer), "test_only")]), "every statistical/source field remains identical")
  check(identical(validate_complete_trial_inputs(rule, kernel_design, scenario, run), rule$config),
        "real strict validator accepts the compatible local copy")
  for (flag in list(TRUE, NULL, NA, 0L, "FALSE", c(FALSE, FALSE))) {
    invalid <- outer; invalid["test_only"] <- list(flag)
    rejects(.production_kernel_design(invalid, FALSE), "missing/malformed/opposite outer qualification rejected")
  }
  debug_design <- saved$design_spec
  check(identical(.production_kernel_design(debug_design, TRUE), debug_design),
        "production handoff-debug design remains byte-for-byte identical")
  profiles <- data.frame(profile_id = "unit_test_P1", R = 1L, B = 50L, B_boot = 100L)
  schedule <- data.frame(phase = "calibration", scenario_id = "H1", replicate_id = 1L,
    component = names(streams), rng_state = vapply(streams, paste, character(1), collapse = ":"),
    stringsAsFactors = FALSE)
  sources <- trial_batch_source_fingerprints(tsah_source_files("production"))
  context <- list(schema = "tsah_production_context_v1", purpose = "calibration",
    mode = "formal_calibration", test_only = FALSE,
    task_namespace = "unit_P1_mock_contract", calibration_id = "unit_P1_no_search",
    candidate_id = rule$rule_id, search_signature = "unit_contract_no_search_evidence",
    target_rule_id = rule$rule_id, budget = list(R = 1L, B = 50L, B_boot = 100L),
    source_fingerprints = sources, streams = list(H1 = list(`1` = streams)),
    rng_schedule = schedule, shared_reservoirs = list(H1 = list(`1` = reservoir)),
    unit_contract_only_no_trial = TRUE)
  rejects(.production_budget(context$budget, formal = TRUE),
    "contract R1/B50/bootstrap100 cannot be accepted as formal search budget")
  namespace <- context$task_namespace
  task_id <- paste(namespace, "calibration", "H1", "unit_test_P1", "00001", sep = "__")
  prepare <- function(design = outer, ctx = context) prepare_trial_batch(rule, design,
    list(H1 = scenario), phase = "calibration", profiles = profiles,
    master_seed = 20261026L, representative_tasks = task_id,
    source_files = sources$path, production_context = ctx)
  batch <- prepare()
  check(identical(batch$design_spec, outer) && identical(batch$test_only, FALSE),
        "real batch preparer stores original outer design")
  check(nrow(batch$tasks) == 1L && identical(batch$streams$H1[[1L]], streams),
        "real batch preparer uses only existing named states")
  check(identical(batch$production_context$shared_reservoirs$H1[[1L]], reservoir),
        "existing saved baseline reservoir retained without generating a reservoir")
  check(isTRUE(.batch4_validate(batch)), "prepared contract batch seals and validates")
  rejects(prepare(debug_design), "formal-shaped production context cannot promote a debug design")
  rejects(prepare_trial_batch(rule, outer, list(H1 = scenario), phase = "workflow",
      profiles = profiles, master_seed = 20261026L, source_files = sources$path),
    "ordinary workflow preparer retains strict debug qualification guard")
  compact <- context[setdiff(names(context), c("streams", "rng_schedule", "shared_reservoirs"))]
  compact$execution_context_signature <- .simulation_signature(context)
  production_run <- list(seed = 20261026L, B = 50L, B_boot = 100L,
    mode = "formal_calibration", test_only = FALSE, not_calibrated = TRUE,
    batch_phase = "calibration", profile_id = "unit_test_P1", task_id = task_id,
    production_execution_context = compact)
  real_kernel <- simulate_complete_trial
  on.exit(assign("simulate_complete_trial", real_kernel, envir = .GlobalEnv), add = TRUE)
  mock <- function(target_rule, design_spec, scenario_spec, run_spec, failure_dir,
                   component_streams, stage2_reservoir) {
    # The P1 regression is meaningful only if the original, strict validator is
    # called here rather than replaced by an always-successful dummy kernel.
    validate_complete_trial_inputs(target_rule, design_spec, scenario_spec, run_spec)
    calls <<- calls + 1L
    captured <<- list(design = design_spec, run = run_spec, streams = component_streams)
    if (fail_kernel) stop("intentional_unit_kernel_error_no_statistical_decision")
    result <- saved
    result$target_rule <- target_rule; result$design_spec <- design_spec
    result$scenario_spec <- scenario_spec; result$run_spec <- run_spec
    result$streams <- component_streams
    record_context <- list(data = result$data, gate = result$gate, target = result$target,
      plan = result$plan, implementation = result$implementation, outcomes = result$outcomes,
      analysis = result$analysis, stage1_fixture_used = FALSE)
    result$record <- complete_trial_record(record_context, design_spec, scenario_spec,
      run_spec, target_rule, test_mode = FALSE)
    result
  }
  assign("simulate_complete_trial", mock, envir = .GlobalEnv)
  dispatch <- function(design = outer, run = production_run, states = streams,
                       baselines = reservoir) simulate_production_trial(rule, design, scenario,
    run, failure_dir = file.path(output_dir, "unused_mock_failure_dir"),
    component_streams = states, stage2_reservoir = baselines)
  output <- dispatch()
  check(calls == 1L && identical(captured$design, kernel_design),
        "production wrapper reaches real strict validator using only compatible local design")
  check(identical(output$design_spec, outer) && identical(output$kernel_design_spec, kernel_design),
        "result retains both original production and actual kernel designs")
  check(identical(output$record$test_only, FALSE) && isTRUE(output$kernel_record$test_only),
        "outer and kernel qualification are independently retained")
  check(identical(output$streams, streams) && identical(captured$streams, streams),
        "adapter does not change actual named states")
  check(identical(output$production_execution$production_design_signature,
        .simulation_signature(outer)) && identical(output$production_execution$kernel_design_signature,
        .simulation_signature(kernel_design)), "both design signatures bind exact specifications")
  check(identical(output$data, saved$data) && identical(output$analysis, saved$analysis),
        "saved scientific objects are reused by mock, no new numerical results")
  view <- .production_kernel_audit_view(output)
  check(identical(view$design_spec, kernel_design) && identical(view$record, output$kernel_record),
        "actual audit projection recovers kernel design and record")
  check(is.numeric(.validate_complete_audit_result(view)), "strict real audit validator accepts projected kernel view")
  rejects(.validate_complete_audit_result(output), "strict legacy audit writer still rejects outer production view")
  for (field in c("design_spec", "kernel_design_spec")) {
    changed <- output; changed[[field]]$kappa <- .4
    rejects(.production_kernel_audit_view(changed), paste("changed", field, "signature rejected"))
  }
  changed <- output; changed$kernel_record$phi_pos <- 1L - changed$kernel_record$phi_pos
  rejects(.production_kernel_audit_view(changed), "changed kernel record signature rejected")
  bad_calls <- calls
  rejects(dispatch(debug_design), "formal-shaped wrapper refuses debug design before mocked kernel")
  invalid <- production_run; invalid$B <- 51L
  rejects(dispatch(run = invalid), "budget drift rejected before mocked kernel")
  invalid <- production_run; invalid$production_execution_context$target_rule_id <- "wrong_rule"
  rejects(dispatch(run = invalid), "rule identity drift rejected before mocked kernel")
  invalid <- production_run; invalid$production_execution_context$source_fingerprints$md5[1L] <- strrep("0", 32L)
  rejects(dispatch(run = invalid), "source fingerprint drift rejected before mocked kernel")
  rejects(dispatch(states = streams[-1L]), "missing component state rejected before mocked kernel")
  changed_reservoir <- reservoir; changed_reservoir$capacity_M <- reservoir$capacity_M + 1L
  rejects(dispatch(baselines = changed_reservoir), "changed saved reservoir rejected before mocked kernel")
  check(calls == bad_calls, "invalid production requests never reached mocked kernel")
  debug_context <- compact; debug_context$test_only <- TRUE
  debug_context$mode <- "calibration_handoff_debug"
  debug_run <- production_run; debug_run$test_only <- TRUE
  debug_run$mode <- "calibration_handoff_debug"; debug_run$batch_phase <- "calibration_handoff_debug"
  debug_run$production_execution_context <- debug_context
  debug_output <- dispatch(debug_design, debug_run)
  check(identical(debug_output$design_spec, debug_design) &&
    identical(debug_output$kernel_design_spec, debug_design) && isTRUE(debug_output$record$test_only),
    "matching handoff-debug contract retains original design and test-only status")
  calls_before_batch <- calls
  batch_path <- file.path(output_dir, "synthetic_mock_batch_NOT_FORMAL_EVIDENCE")
  ran <- run_trial_batch(batch, batch_path)
  check(calls == calls_before_batch + 1L && ran$manifest$status == "completed",
        "actual repeat dispatcher and production wrapper call only mocked kernel once")
  audit <- file.path(batch_path, "representative_audits", task_id)
  check(file.exists(file.path(audit, "artifact_manifest.csv")) &&
    file.exists(file.path(audit, "production_artifact_manifest.csv")),
    "actual representative writer completed both kernel and production artifact manifests")
  check(identical(readRDS(file.path(audit, "production_design_spec.rds")), outer) &&
    identical(readRDS(file.path(audit, "kernel_design_spec.rds")), kernel_design),
    "representative audit persists both unmodified design specifications")
  check(isTRUE(readRDS(file.path(audit, "replicate.rds"))$design_spec$test_only) &&
    identical(readRDS(file.path(audit, "production_record.rds"))$test_only, FALSE),
    "kernel packet and separately saved outer record have distinct explicit qualifications")
  audit_manifest <- utils::read.csv(file.path(audit, "production_artifact_manifest.csv"), stringsAsFactors = FALSE)
  check(identical(unname(tools::md5sum(file.path(audit, audit_manifest$file))), audit_manifest$md5),
        "both design artifacts and production evidence match saved manifest hashes")
  checkpoint <- file.path(batch_path, "trials", paste0(task_id, ".rds"))
  before_checkpoint <- unname(tools::md5sum(checkpoint)); calls_before_resume <- calls
  resumed <- run_trial_batch(batch, batch_path, resume = TRUE)
  check(calls == calls_before_resume && resumed$manifest$status == "completed" &&
    identical(before_checkpoint, unname(tools::md5sum(checkpoint))),
    "completed task resume does not repeat even the mocked execution")
  rejects(run_trial_batch(batch, tempfile("forbidden-runner-"), test_runner = mock),
    "formal-shaped public batch still rejects test_runner override")
  fail_kernel <- TRUE
  failure_path <- file.path(output_dir, "intentional_mock_error_NOT_FORMAL_EVIDENCE")
  error <- rejects(run_trial_batch(batch, failure_path), "engineering error stops real dispatcher")
  failed <- readRDS(file.path(failure_path, "checkpoint.rds"))
  check(inherits(error, "tsah_pilot_execution_error") && failed$status == "failed" &&
    failed$records$status == "failed" && is.na(failed$records$phi_pos) &&
    failed$records$decision_status == "unknown", "engineering error never becomes statistical nonrejection")
  check(length(list.files(file.path(failure_path, "failures"), "\\.rds$")) == 1L,
        "engineering error retains one durable failure snapshot")
  check(identical(outer_before, serialize(outer, NULL, version = 3L)) &&
    identical(original_bytes, serialize(saved, NULL, version = 3L)) &&
    identical(original_hash, unname(tools::md5sum(path))), "outer input and original historical packet unchanged")
  check(identical(seed_before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
    get(".Random.seed", .GlobalEnv) else NULL) && identical(kind_before, RNGkind()),
    "entire contract suite preserves caller RNG")
  writeLines(c("UNIT CONTRACT OUTPUT ONLY — NOT FORMAL CALIBRATION EVIDENCE",
    "The formal-shaped R1/B50/Bboot100 context intentionally fails the formal budget profile.",
    "Scientific rows, outcomes, planning and bootstrap results are copied from one existing packet.",
    "simulate_complete_trial was replaced in memory by a mock calling the real input validator.",
    "No real trial, DGP, prediction or bootstrap execution occurred; no winner is created."),
    file.path(output_dir, "QUALIFICATION.txt"))
  report <- list(status = "passed", checks = checks,
    qualification = "test_only_synthetic_adapter_contract_NOT_FORMAL_EVIDENCE",
    mock_kernel_calls = calls, mock_completed_batch_tasks = 1L,
    intentional_mock_failed_tasks = 1L, completed_resume_additional_mock_calls = 0L,
    actual_trial_kernel_executions = 0L, patient_generations = 0L,
    prediction_draws = 0L, bootstrap_draws = 0L,
    formal_calibration_executions = 0L, formal_validation_executions = 0L,
    source_fingerprints = sources, original_packet_md5 = original_hash,
    actual_formal_budget_evidence = FALSE, true_winner_created = FALSE)
  jsonlite::write_json(report, file.path(output_dir, "test_result.json"),
    pretty = TRUE, auto_unbox = TRUE, null = "null", na = "null", digits = 16)
  cat("P1 production/kernel adapter checks passed:", checks,
      "; mock kernel calls:", calls, "; true trial/DGP/bootstrap/formal executions: 0.\n")
  invisible(report)
}

# Separate incremental check: the public preparer must reject mismatched design
# qualifications before either scheduler or reservoir constructor is entered.
# The complete frozen preparation/scenarios are READ from Batch12, never rebuilt.
run_production_preparer_qualification_tests <- function(output_dir) {
  if (!is.character(output_dir) || length(output_dir) != 1L ||
      dir.exists(output_dir) || file.exists(output_dir)) stop("Use a NEW incremental-test directory.")
  dir.create(output_dir, recursive = TRUE)
  checks <- 0L; scheduler_calls <- 0L; reservoir_calls <- 0L
  originals <- list(make_production_component_streams = make_production_component_streams,
                    make_stage2_reservoir = make_stage2_reservoir)
  on.exit(for (name in names(originals)) assign(name, originals[[name]], envir = .GlobalEnv), add = TRUE)
  assign("make_production_component_streams", function(...) {
    scheduler_calls <<- scheduler_calls + 1L
    stop("Incremental qualification test forbids scheduler entry.")
  }, envir = .GlobalEnv)
  assign("make_stage2_reservoir", function(...) {
    reservoir_calls <<- reservoir_calls + 1L
    stop("Incremental qualification test forbids reservoir entry.")
  }, envir = .GlobalEnv)
  seed_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  kind_before <- RNGkind()
  preparation_path <- "results/batch12_preflight/20261027_batch12/preparation.rds"
  scenario_path <- "results/batch12_preflight/20261027_batch12/reference_scenario_specifications.rds"
  input_hashes <- tools::md5sum(c(preparation_path, scenario_path))
  preparation <- readRDS(preparation_path); scenarios <- readRDS(scenario_path)
  design <- list(manuscript_commit = preparation$config$manuscript_commit,
    kappa = .5, rho_min = .1, alpha_star = .05, xi = .5,
    cc_cap_rule = "M", source_model = "six_main_effects", not_calibrated = TRUE)
  messages <- character()
  for (flag in list(TRUE, NULL)) {
    bad_design <- design; bad_design["test_only"] <- list(flag)
    error <- tryCatch({
      prepare_hybrid_calibration(preparation, bad_design, scenarios,
        budget = list(R = 2000L, B = 1000L, B_boot = 1000L), master_seed = 20261106L,
        calibration_id = "unit_P1_rejected_before_rng", mode = "formal_calibration",
        source_files = tsah_source_files("production"), prior_rng_schedule_files = character())
      NULL
    }, error = identity)
    if (!inherits(error, "error") ||
        !grepl("Production design qualification disagrees", conditionMessage(error), fixed = TRUE) ||
        scheduler_calls != 0L || reservoir_calls != 0L) {
      stop("P1 public preparer failed to reject qualification before allocation.", call. = FALSE)
    }
    checks <- checks + 1L; messages <- c(messages, conditionMessage(error))
  }
  if (!identical(seed_before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
      get(".Random.seed", .GlobalEnv) else NULL) || !identical(kind_before, RNGkind()) ||
      !identical(input_hashes, tools::md5sum(c(preparation_path, scenario_path)))) {
    stop("Incremental tests changed RNG or historical input bytes.", call. = FALSE)
  }
  report <- list(status = "passed", checks = checks,
    qualification = "negative_unit_contract_preparer_never_reached_allocation",
    messages = messages, scheduler_calls = scheduler_calls, reservoir_calls = reservoir_calls,
    patient_generations = 0L, actual_trial_kernel_executions = 0L,
    bootstrap_draws = 0L, formal_calibration_executions = 0L, formal_validation_executions = 0L,
    source_fingerprints = trial_batch_source_fingerprints(tsah_source_files("production")),
    historical_input_files_md5 = as.list(input_hashes))
  jsonlite::write_json(report, file.path(output_dir, "test_result.json"),
    pretty = TRUE, auto_unbox = TRUE, null = "null", digits = 16)
  cat("P1 public-preparer qualification checks passed:", checks,
      "; scheduler/reservoir/actual-trial/formal executions: 0.\n")
  invisible(report)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if (length(args) == 1L) run_production_kernel_adapter_tests(args[[1L]]) else if (
      length(args) == 2L && args[[2L]] == "early-preparer") {
    run_production_preparer_qualification_tests(args[[1L]])
  } else stop("Use NEW_OUTPUT [early-preparer].")
}
