# Independent integration guards. Synthetic arithmetic is never formal evidence.
# No complete simulated trial runs. The synthetic-count helper may allocate
# baseline reservoirs/component streams; these are not Monte Carlo trial results.
source("R/load_validation.R", local = FALSE)

run_handoff_production_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Production-handoff test failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
  ineligible <- function(expr) {
    result <- tryCatch(force(expr), error = identity)
    inherits(result, "error") || (is.list(result) && !isTRUE(result$ready))
  }
  contract <- validation_handoff_contract()
  check(isTRUE(contract$production_handoff_connected), "producer adapter connection is implemented")
  check("independent_validation_not_yet_required_to_have_passed" %in% contract$requirements,
        "readiness does not circularly require validation passing")
  for (name in c("prepare_calibration_candidates", "run_hybrid_calibration_debug",
                 "run_hybrid_calibration")) {
    check(!exists(name, mode = "function"), paste("validation loader excludes", name))
  }
  expected <- c("calibration_selection", "frozen_bundle", "calibration_evidence", "output_dir")
  check(identical(head(names(formals(run_independent_validation)), 4L), expected),
        "historical formal-entry positional arguments preserved")
  check(!any(c("test_runner", "fake_runner", "force", "override") %in%
        names(formals(run_independent_validation))), "public production entry has no injection override")

  selection <- jsonlite::read_json("results/batch5_debug/20261026_batch5/selection.json",
                                  simplifyVector = TRUE)
  claimed <- list(selected_candidate_id = "manual-winner", mode = "formal_calibration",
    calibration_status = "calibrated", admissible = TRUE, test_only = FALSE,
    not_calibrated = FALSE)
  debug <- claimed; debug$mode <- "calibration_debug"; debug$test_only <- TRUE
  bogus_evidence <- c(list(schema = "tsah_calibration_evidence_v1"), claimed)
  fixture <- make_validation_debug_fixture()
  names_to_trap <- intersect(c("make_complete_trial_streams", "make_production_component_streams",
    "generate_stage1_cohort", "generate_stage2_baselines", "make_stage2_reservoir",
    "prepare_simulation_scenario", "simulate_complete_trial", "simulate_production_trial",
    "prepare_trial_batch", "run_trial_batch"), ls(.GlobalEnv))
  saved <- setNames(lapply(names_to_trap, get, envir = .GlobalEnv), names_to_trap)
  on.exit(for (name in names(saved)) assign(name, saved[[name]], envir = .GlobalEnv), add = TRUE)
  set.seed(735219L); original_rng <- .Random.seed; original_kind <- RNGkind()
  calls <- 0L
  trap <- function(...) { calls <<- calls + 1L; stop("unexpected RNG, data or trial dispatch") }
  for (name in names_to_trap) assign(name, trap, envir = .GlobalEnv)
  result <- run_independent_validation(selection)
  check(result$status == "not_ready_no_selected_rule" && !result$ready,
        "actual saved null winner stops formal entry")
  check(result$formal_trial_executions == 0L && !result$streams_allocated &&
        !result$patient_data_generated, "null winner allocates no formal work")
  check(!check_validation_readiness(claimed)$ready,
        "manual winner with favorable flags is insufficient")
  check(!check_validation_readiness(debug)$ready, "debug winner cannot be formal")
  check(!check_validation_readiness(claimed, fixture)$ready,
        "unselected manuscript fixture cannot replace formal bundle")
  check(ineligible(adapt_calibration_evidence(bogus_evidence)),
        "adapter does not trust hand-written status fields")
  check(ineligible(check_validation_readiness(claimed, calibration_evidence = bogus_evidence)),
        "bogus named evidence cannot make readiness true")
  check(rejects(run_independent_validation(selection, test_runner = function(...) NULL)),
        "formal public entry rejects caller-supplied runner")
  check(ineligible(make_independent_validation_plan(bogus_evidence, NULL,
        R = 1L, master_seed = 20261030L, validation_id = "unit_rejected_plan",
        prior_rng_schedule_files = character())), "invalid evidence cannot prepare formal plan")
  check(calls == 0L, "every rejected path stops before RNG data or dispatch")
  check(identical(original_rng, .Random.seed) && identical(original_kind, RNGkind()),
        "caller RNG untouched by all readiness and rejection checks")
  for (name in names(saved)) assign(name, saved[[name]], envir = .GlobalEnv)

  # Exercise the same private dispatcher in a local test environment. The real
  # validator rejects this unit plan; no global production validator is changed.
  # Every emitted mock artifact remains unit_test/test_only with formal count 0.
  scratch <- tempfile("handoff-dispatch-unit-")
  dir.create(scratch)
  on.exit(unlink(scratch, recursive = TRUE), add = TRUE)
  dispatch_path <- file.path(scratch, "dispatch")
  unit_plan <- list(schema = "unit_test_dispatch_not_formal_evidence",
    mode = "unit_test_validation_dispatch", validation_id = "unit_dispatch",
    calibration_id = "unit_count_fixture", frozen_design_id = "unit_frozen",
    evidence_signature = "unit_evidence", budget = list(R=1L,B=50L,B_boot=100L),
    master_seed = 1L, source_fingerprints = data.frame(), runtime_environment = list(),
    prior_rng_sources = data.frame(), prior_rng_state_count = 0L,
    rng_scheme = "unit_no_rng", capacity_M = 0L,
    validation_plan_signature = "unit_plan_not_production",
    frozen_bundle = list(test_only=TRUE), calibration_evidence = list(test_only=TRUE),
    scenarios = list(), rng_schedule = data.frame(), batch = list(unit_test=TRUE),
    output_dir = .complete_audit_directory(dispatch_path, must_be_new = TRUE),
    test_only = TRUE, unit_test = TRUE)
  check(rejects(.validate_independent_validation_plan(unit_plan)),
        "real production validator rejects dispatcher unit plan")
  fake_state <- new.env(parent = emptyenv())
  fake_state$calls <- 0L; fake_state$resume <- logical(); fake_state$fail <- FALSE
  local_env <- new.env(parent = environment(.run_validation_dispatch))
  local_env$.validate_independent_validation_plan <- function(plan, ...) {
    if (!isTRUE(plan$unit_test) || !isTRUE(plan$test_only)) stop("Only unit dispatch plans here")
    TRUE
  }
  local_env$run_trial_batch <- function(batch, output_dir, resume, progress) {
    fake_state$calls <- fake_state$calls + 1L
    fake_state$resume <- c(fake_state$resume, resume)
    if (!dir.exists(output_dir)) dir.create(output_dir)
    if (fake_state$fail) stop("unit_dispatch_failure_no_trial")
    list(unit_test=TRUE, test_only=TRUE, formal_trial_executions=0L)
  }
  local_env$write_trial_batch_tables <- function(result) invisible(NULL)
  local_env$.independent_validation_outputs <- function(plan, path, execution_complete) {
    list(status = list(test_only=TRUE, unit_test=TRUE, formal_trial_executions=0L,
      classification=if (execution_complete) "unit_dispatch_completed" else "incomplete_execution"),
      test_only=TRUE, formal_trial_executions=0L)
  }
  dispatch <- .run_validation_dispatch
  environment(dispatch) <- local_env
  mock_result <- dispatch(unit_plan, dispatch_path)
  check(fake_state$calls == 1L && mock_result$test_only &&
        mock_result$formal_trial_executions == 0L, "private dispatch routes unit-only fake batch")
  check(identical(readRDS(file.path(dispatch_path,"validation_plan.rds")), unit_plan),
        "dispatch saves original unit plan without promotion")
  dispatch(unit_plan, dispatch_path, resume=TRUE)
  check(fake_state$calls == 2L && identical(fake_state$resume, c(FALSE,TRUE)),
        "dispatch forwards resume to existing repeat engine")
  changed <- unit_plan; changed$budget$R <- 2L
  check(rejects(dispatch(changed, dispatch_path, resume=TRUE)),
        "dispatch refuses a different plan during resume")
  fake_state$fail <- TRUE
  failed_path <- file.path(scratch, "failure")
  failed_plan <- unit_plan
  failed_plan$output_dir <- .complete_audit_directory(failed_path, must_be_new=TRUE)
  failed <- tryCatch(dispatch(failed_plan, failed_path), error=identity)
  check(inherits(failed,"tsah_independent_validation_error") &&
        inherits(failed$parent,"error"), "dispatch preserves engineering error class and cause")
  check(file.exists(file.path(failed_path,"validation_failure_001.rds")),
        "dispatch preserves a numbered failure artifact")

  # Independent endpoints use binom.test rather than the implementation helper.
  b0 <- stats::binom.test(0L, 100L)$conf.int
  b1 <- stats::binom.test(100L, 100L)$conf.int
  check(b0[[2L]] < .05 && b1[[1L]] > .80,
        "predeclared synthetic counts naturally satisfy original MC inequalities")
  check(stats::binom.test(0L, 5L)$conf.int[[2L]] > .05,
        "real R5 workflow cannot produce a null-admissible winner")
  check(is.na(classify_validation_counts(list(r=0L,u=1L,R=100L),
    list(r=100L,u=0L,R=100L))$CP_bounds$point_probability[[1L]]),
    "unknown decisions do not become favorable point probabilities")

  # Shared producer/adapter/freezer success with synthetic records stays separate
  # from the real public readiness/dispatch gate. The helper generates no trial.
  source("tests/test_calibration_handoff.R", local = FALSE)
  unit_kernel_calls <- 0L
  saved_kernel <- simulate_complete_trial
  assign("simulate_complete_trial", function(...) {
    unit_kernel_calls <<- unit_kernel_calls + 1L
    stop("No complete Monte Carlo trial is authorized in synthetic-count tests")
  }, envir = .GlobalEnv)
  on.exit(assign("simulate_complete_trial", saved_kernel, envir = .GlobalEnv), add = TRUE)
  unit <- make_unit_handoff_fixture()
  evidence <- make_calibration_evidence(unit$search, unit$records, TRUE)
  adapted <- adapt_calibration_evidence(evidence)
  frozen <- freeze_calibration_winner(evidence)
  check(!is.null(evidence$selected_candidate_id) &&
        all(evidence$candidate_assessments$meets_MC),
        "shared producer successfully selects from naturally passing count fixture")
  check(!adapted$ready && evidence$test_only && frozen$test_only &&
        identical(frozen, adapted$frozen_design),
        "successful recomputation and freeze retain ineligible unit provenance")
  unit_rng <- .Random.seed
  rejected_unit <- run_independent_validation(evidence$selection, frozen, evidence)
  check(!rejected_unit$ready && rejected_unit$formal_trial_executions == 0L &&
        !rejected_unit$streams_allocated && !rejected_unit$patient_data_generated,
        "successful synthetic handoff cannot enter real formal dispatcher")
  check(identical(unit_rng, .Random.seed), "unit artifact rejection allocates no validation streams")
  check(rejects(.validate_frozen_calibrated_bundle(frozen)),
        "public formal bundle validator rejects successful synthetic freeze")
  reseal <- function(x) { x$integrity_signature <- .simulation_signature(
    x[setdiff(names(x), "integrity_signature")]); x }
  changed <- evidence
  alternative_id <- setdiff(unit$metadata$candidate_id, evidence$selected_candidate_id)[1L]
  changed$selected_candidate_id <- alternative_id
  changed$selection$selected_candidate_id <- alternative_id
  check(rejects(adapt_calibration_evidence(reseal(changed))),
        "re-signed alternative existing winner is rejected by recomputed ordering")
  changed <- evidence
  i <- which(changed$requested_trial_records$scenario_id == "H1")[1L]
  for (field in c("phi_pos", "phi2", "stage2_positive")) changed$requested_trial_records[[field]][i] <- 0L
  check(rejects(adapt_calibration_evidence(reseal(changed))),
        "coherent changed raw decision requires new mathematical evidence not a new hash")
  check(unit_kernel_calls == 0L, "synthetic successful handoff used zero complete random trials")
  cat("Production-handoff independent integration checks passed:", checks,
      "; zero complete trial calls; synthetic-count reservoirs only.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_handoff_production_tests()
