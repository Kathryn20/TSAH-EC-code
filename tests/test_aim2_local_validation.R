# Primary Validation-entry guards only. All inputs below are absent, unqualified,
# or malformed. No streams, reservoirs, patients, random trials or formal
# validation observations may be created by this test.

run_aim2_local_validation_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Local Validation check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr, label, class = "error") {
    value <- tryCatch({ force(expr); NULL }, error = identity)
    check(inherits(value, class), label)
    invisible(value)
  }
  root <- normalizePath(".", winslash = "/", mustWork = TRUE)
  entry <- file.path(root, "user", "aim2_validation.R")
  saved_calibration <- file.path(root, "results", "aim2_local_calibration",
    "20261110_local01", "calibration_output.rds")
  check(file.exists(entry) && file.exists(saved_calibration),
        "the maintained entry and saved unqualified local Calibration output exist")
  protected_paths <- c(entry, saved_calibration)
  protected_hashes <- tools::md5sum(protected_paths)
  scratch <- tempfile("aim2-local-validation-test-")
  stopifnot(dir.create(scratch))
  scratch <- normalizePath(scratch, winslash = "/", mustWork = TRUE)
  on.exit(unlink(scratch, recursive = TRUE), add = TRUE)
  on.exit(setwd(root), add = TRUE)

  set.seed(710041L)
  original_rng <- .Random.seed
  original_kind <- RNGkind()
  original_namespaces <- sort(loadedNamespaces())
  scope <- new.env(parent = globalenv())
  sys_scope <- new.env(parent = globalenv())
  setwd(scratch)
  source(entry, local = scope)
  sys.source(entry, envir = sys_scope)
  check(identical(getwd(), scratch) && identical(.Random.seed, original_rng) &&
          identical(RNGkind(), original_kind),
        "source and sys.source from an unrelated directory preserve cwd and RNG")
  check(identical(sort(loadedNamespaces()), original_namespaces),
        "loading the entry defines interfaces without loading runtime packages")
  public <- c("aim2_validation_config", "prepare_aim2_validation",
              "run_aim2_validation", "read_aim2_validation")
  check(all(vapply(public, exists, logical(1), envir = scope,
                   mode = "function", inherits = FALSE)) &&
          all(vapply(public, exists, logical(1), envir = sys_scope,
                     mode = "function", inherits = FALSE)),
        "both loading methods define the four public interfaces in the chosen scope")

  config <- scope$aim2_validation_config("missing-rule", seed = 2026111041L)
  check(identical(config$R_validation, 4000L) &&
          identical(config$seed, 2026111041L) && is.null(config$frozen_design) &&
          is.null(config$calibration_evidence) && is.null(config$rng_registry_dir),
        "configuration retains explicit seed, independent budget and absent handoff")
  check(!file.exists("missing-rule") && identical(getwd(), scratch) &&
          identical(.Random.seed, original_rng) && identical(RNGkind(), original_kind) &&
          identical(sort(loadedNamespaces()), original_namespaces),
        "constructing inputs creates no output and leaves caller state unchanged")
  check(!any(c("B", "B_boot") %in% names(config)) &&
          !any(c("B", "B_boot") %in% names(formals(scope$aim2_validation_config))),
        "the primary constructor cannot override frozen prediction or bootstrap budgets")
  for (name in public) {
    check(!any(c("test_runner", "fake_runner", "force", "override") %in%
                 names(formals(scope[[name]]))),
          paste("public entry provides no runner or qualification bypass:", name))
  }

  # The private loader remains replaceable in a source(..., local=...) session.
  # Runtime functions themselves live in the existing global engine environment.
  # Reinstall tripwires AFTER each load so a reload cannot bypass this test.
  check(exists(".aim2_validation_load", envir = scope, mode = "function",
               inherits = FALSE), "the runtime loader belongs to the entry scope")
  definition_loader <- scope$.aim2_validation_load
  setwd(root)
  definition_loader()
  setwd(scratch)
  guarded_names <- c("make_complete_trial_streams", "make_calibration_debug_streams",
    "make_validation_debug_streams", "make_production_component_streams",
    "prepare_simulation_scenario", "calibrate_prototype_truth",
    "generate_stage1_cohort", "generate_stage2_baselines", "make_stage2_reservoir",
    "make_validation_debug_fixture", "make_independent_validation_plan",
    "prepare_validation_debug", "prepare_trial_batch", "prepare_hybrid_calibration",
    "prepare_hybrid_calibration_debug", "run_hybrid_calibration",
    "run_hybrid_calibration_debug", "run_validation_debug", ".run_validation_dispatch",
    "run_trial_batch", "simulate_complete_trial", "simulate_production_trial")
  guarded_had <- setNames(vapply(guarded_names, exists, logical(1),
    envir = .GlobalEnv, inherits = FALSE), guarded_names)
  guarded_originals <- setNames(lapply(guarded_names, function(name) {
    if (guarded_had[[name]]) get(name, envir = .GlobalEnv, inherits = FALSE) else NULL
  }), guarded_names)
  calls <- new.env(parent = emptyenv())
  calls$count <- 0L
  calls$names <- character()
  guarded_loader <- function(debug = FALSE) {
    definition_loader(debug = debug)
    for (name in guarded_names) {
      tripwire <- local({
        guarded_name <- name
        function(...) {
          calls$count <- calls$count + 1L
          calls$names <- c(calls$names, guarded_name)
          stop("RNG, data generation and trial dispatch are outside this test: ",
               guarded_name, call. = FALSE)
        }
      })
      assign(name, tripwire, envir = .GlobalEnv)
    }
    invisible(NULL)
  }
  assign(".aim2_validation_load", guarded_loader, envir = scope)
  on.exit({
    assign(".aim2_validation_load", definition_loader, envir = scope)
    for (name in guarded_names) {
      if (guarded_had[[name]]) assign(name, guarded_originals[[name]], envir = .GlobalEnv)
      else if (exists(name, envir = .GlobalEnv, inherits = FALSE)) {
        rm(list = name, envir = .GlobalEnv)
      }
    }
  }, add = TRUE)
  setwd(root)
  guarded_loader()
  setwd(scratch)

  # Invalid configuration must be rejected before allocating any execution work.
  unknown <- config; unknown$unused_input <- TRUE
  rejects(scope$prepare_aim2_validation(unknown), "unknown outer fields are rejected")
  duplicate <- c(config, list(seed = 2026111042L))
  rejects(scope$prepare_aim2_validation(duplicate), "duplicate outer fields are rejected")
  for (name in c("B", "B_boot")) {
    changed <- config; changed[[name]] <- 2L
    rejects(scope$prepare_aim2_validation(changed),
            paste("frozen numerical budget cannot be overridden:", name))
  }
  for (name in c("R_validation", "seed")) {
    invalid <- list(0L, -1L, 1.5, NA_real_, Inf, c(1L, 2L), TRUE, "1")
    for (i in seq_along(invalid)) {
      changed <- config
      changed[[name]] <- invalid[[i]]
      changed$output_dir <- file.path(scratch, paste0("invalid-", name, "-", i))
      rejects(scope$prepare_aim2_validation(changed),
              paste("invalid positive integer is rejected:", name, i))
      check(!file.exists(changed$output_dir),
            paste("invalid input creates no output:", name, i))
    }
  }
  check(!file.exists("missing-rule") && calls$count == 0L &&
          identical(.Random.seed, original_rng) && identical(RNGkind(), original_kind),
        "input failures precede all stream, patient and controller calls")

  stopped_case <- function(label, evidence = NULL, frozen = NULL,
                           allowed_status = "not_ready_no_selected_rule") {
    path <- file.path(scratch, label)
    cfg <- scope$aim2_validation_config(path, seed = 2026111041L,
      frozen_design = frozen, calibration_evidence = evidence, R_validation = 1L)
    error <- rejects(scope$prepare_aim2_validation(cfg),
      paste("unqualified handoff stops with the named readiness condition:", label),
      class = "tsah_validation_not_ready")
    check(identical(getwd(), scratch) && calls$count == 0L &&
            identical(.Random.seed, original_rng) && identical(RNGkind(), original_kind),
          paste("readiness stop precedes all RNG/data and restores cwd:", label))
    check(all(file.exists(file.path(path, c("readiness.json", "validation_output.rds")))),
          paste("readiness and user-facing stopped output are saved:", label))
    output <- readRDS(file.path(path, "validation_output.rds"))
    ready <- jsonlite::read_json(file.path(path, "readiness.json"), simplifyVector = TRUE)
    check(output$status %in% allowed_status && ready$status %in% allowed_status &&
            identical(output$status, ready$status) && identical(ready$ready, FALSE),
          paste("saved status reports the actual handoff reason:", label))
    check(identical(output$streams_allocated, FALSE) &&
            identical(output$patient_data_generated, FALSE) &&
            identical(ready$stage, "pre_rng_pre_data") &&
            identical(output$formal_ready, FALSE),
          paste("saved artifacts record the pre-RNG stop without an allocation:", label))
    check(is.null(output$selected_candidate_id) && is.null(output$frozen_design) &&
            is.null(ready$selected_candidate_id),
          paste("no qualified winner or frozen design is manufactured:", label))
    check(identical(output$classification, "not_performed") &&
            identical(output$formal_validation_status, "not_performed") &&
            identical(ready$formal_validation_status, "not_performed") &&
            output$formal_validation_trials == 0L && output$debug_trials == 0L &&
            ready$formal_trials_executed == 0L,
          paste("saved outputs report zero formal and debug executions:", label))
    schema <- c(scenario_id = "character", R_requested = "integer", R_completed = "integer",
      early_positive = "integer", ate_positive = "integer", early_contribution = "double",
      ate_contribution = "double", pi_plus = "double", mcse = "double", mc_lower = "double",
      mc_upper = "double", mean_new_enrollment = "double", unresolved = "integer")
    check(is.data.frame(output$validation_summary) && nrow(output$validation_summary) == 0L &&
            identical(names(output$validation_summary), names(schema)) &&
            identical(vapply(output$validation_summary, typeof, character(1)), schema),
          paste("a stopped run has a stable typed empty validation summary:", label))
    check(identical(output$readiness, error$readiness) &&
            identical(error$output_dir, output$output_dir),
          paste("the named error identifies its saved readiness and audit directory:", label))
    check(identical(scope$read_aim2_validation(path), output),
          paste("read returns the exact saved stopped result:", label))
    check(!any(grepl("rng_(schedule|streams)[.]csv$|checkpoint[.]rds$|validation(_user)?_plan[.]rds$",
                    list.files(path, recursive = TRUE))),
          paste("stopped output contains no schedule, checkpoint or execution plan:", label))
    hashes <- tools::md5sum(list.files(path, recursive = TRUE, full.names = TRUE))
    rejects(scope$prepare_aim2_validation(cfg), paste("existing output is protected:", label))
    rejects(scope$run_aim2_validation(path), paste("a stopped audit cannot execute:", label))
    rejects(scope$run_aim2_validation(path, resume = TRUE),
            paste("a stopped audit cannot resume into execution:", label))
    check(identical(hashes, tools::md5sum(names(hashes))) && calls$count == 0L,
          paste("rejected prepare/run/resume preserve the stopped artifacts:", label))
    invisible(list(output = output, readiness = ready, error = error))
  }

  stopped_case("no-qualified-rule")
  # This is an actual saved local result with no admissible rule, not a fabricated
  # formal selection. The original file must remain byte-for-byte unchanged.
  local_output <- readRDS(saved_calibration)
  check(isTRUE(local_output$test_only) && is.null(local_output$selected_candidate_id) &&
          is.null(local_output$frozen_design),
        "the saved local Calibration result supplies no qualified winner")
  stopped_case("saved-local-output", evidence = saved_calibration,
    allowed_status = c("not_ready_no_selected_rule", "not_ready_debug_only_calibration_source"))
  stopped_case("saved-local-object", evidence = local_output,
    allowed_status = c("not_ready_no_selected_rule", "not_ready_debug_only_calibration_source"))

  # An explicit uncalibrated frozen object does not activate a fallback fixture.
  debug_frozen <- list(schema = "unqualified_primary_entry_probe", mode = "validation_debug",
    test_only = TRUE, not_calibrated = TRUE, formal_validation_status = "not_performed")
  stopped_case("explicit-uncalibrated-design", frozen = debug_frozen,
    allowed_status = c("not_ready_no_selected_rule", "not_ready_debug_only_calibration_source"))

  # A favorable label and ID cannot substitute for traceable production evidence.
  asserted <- local_output
  asserted$status <- "completed_with_winner"
  asserted$selected_candidate_id <- "manually-asserted-debug-winner"
  asserted$frozen_design <- debug_frozen
  asserted_path <- file.path(scratch, "asserted-debug-winner")
  asserted_cfg <- scope$aim2_validation_config(asserted_path, seed = 2026111041L,
    frozen_design = debug_frozen, calibration_evidence = asserted, R_validation = 1L)
  rejects(scope$prepare_aim2_validation(asserted_cfg),
          "a manually asserted debug winner cannot enter primary Validation")
  formal_claim <- list(schema = "tsah_calibration_evidence_v1",
    selected_candidate_id = "manually-asserted-formal-winner", mode = "formal_calibration",
    test_only = FALSE, not_calibrated = FALSE, calibration_status = "calibrated",
    search_complete = TRUE, admissible = TRUE)
  formal_cfg <- scope$aim2_validation_config(file.path(scratch, "asserted-formal-winner"),
    seed = 2026111041L, frozen_design = list(test_only = FALSE,
      calibration_status = "calibrated"), calibration_evidence = formal_claim,
    R_validation = 1L)
  rejects(scope$prepare_aim2_validation(formal_cfg),
          "favorable formal-looking fields without original evidence are rejected")

  # Private routing probes only. No successful production handoff, executable
  # plan or validation observation is manufactured. The public interfaces keep
  # their real argument lists and the global readiness validator stays intact.
  private_names <- c("check_validation_readiness", ".aim2_validation_save_plan",
                     ".aim2_validation_user_plan", ".aim2_validation_run")
  private_had <- setNames(vapply(private_names, exists, logical(1),
    envir = scope, inherits = FALSE), private_names)
  private_originals <- setNames(lapply(private_names, function(name) {
    if (private_had[[name]]) get(name, envir = scope, inherits = FALSE) else NULL
  }), private_names)
  before_unit_files <- tools::md5sum(list.files(scratch, recursive = TRUE, full.names = TRUE))
  private_dispatch_checks <- function() {
    on.exit({
      for (name in private_names) {
        if (private_had[[name]]) assign(name, private_originals[[name]], envir = scope)
        else if (exists(name, envir = scope, inherits = FALSE)) rm(list = name, envir = scope)
      }
    }, add = TRUE)
    unit_selection <- list(selected_candidate_id = "unit-route-only-not-a-qualified-rule",
      test_only = TRUE, unit_test = TRUE, calibration_status = "not_calibrated")
    unit_bundle <- list(schema = "unit_test_routing_bundle_NOT_FORMAL_EVIDENCE",
      test_only = TRUE, unit_test = TRUE, selection = unit_selection,
      implementation_spec = list(B = 1000L, B_boot = 1000L),
      formal_validation_trials = 0L)
    unit_evidence <- list(schema = "unit_test_routing_evidence_NOT_FORMAL_EVIDENCE",
      test_only = TRUE, unit_test = TRUE, selection = unit_selection,
      search_spec = list(master_seed = 2026111040L), formal_validation_trials = 0L)
    unit_readiness <- list(ready = TRUE, status = "unit_stub_routing_only",
      test_only = TRUE, unit_test = TRUE, formal_ready = FALSE,
      formal_validation_status = "not_performed", formal_trials_executed = 0L)
    unit_cfg <- scope$aim2_validation_config(file.path(scratch, "unit-no-output-created"),
      seed = 2026111041L, frozen_design = unit_bundle,
      calibration_evidence = unit_evidence, R_validation = 4000L)
    state <- new.env(parent = emptyenv())
    state$readiness_calls <- list()
    state$save_calls <- list()
    state$plan_calls <- list()
    state$run_calls <- list()
    marker <- list(status = "unit_dispatch_only", test_only = TRUE, unit_test = TRUE,
      formal_ready = FALSE, formal_validation_status = "not_performed",
      formal_validation_trials = 0L, debug_trials = 0L)

    scope$check_validation_readiness <- function(selection, frozen_bundle = NULL,
                                                 calibration_evidence = NULL) {
      check(identical(selection, unit_selection) && identical(frozen_bundle, unit_bundle) &&
              identical(calibration_evidence, unit_evidence),
            "private readiness receives the original unit-marked inputs")
      state$readiness_calls[[length(state$readiness_calls) + 1L]] <-
        list(selection = selection, bundle = frozen_bundle, evidence = calibration_evidence)
      unit_readiness
    }
    scope$.aim2_validation_save_plan <- function(input, bundle, evidence, readiness, fixture) {
      check(identical(bundle, unit_bundle) && identical(evidence, unit_evidence) &&
              identical(readiness, unit_readiness) && identical(fixture, FALSE),
            "primary prepare forwards the unit inputs through the main save route")
      state$save_calls[[length(state$save_calls) + 1L]] <-
        list(input = input, bundle = bundle, evidence = evidence,
             readiness = readiness, fixture = fixture)
      marker
    }
    prepared <- scope$prepare_aim2_validation(unit_cfg)
    check(identical(prepared, marker) && length(state$save_calls) == 1L &&
            identical(state$save_calls[[1L]]$input, unit_cfg) &&
            identical(getwd(), scratch) && !file.exists(unit_cfg$output_dir),
          "primary prepare validates the explicit formal budget then reaches only the private save stub")
    check(!identical(scope$check_validation_readiness,
                     get("check_validation_readiness", envir = .GlobalEnv, inherits = FALSE)),
          "the synthetic ready result is confined to the private source environment")

    too_small <- unit_cfg; too_small$R_validation <- 5L
    rejects(scope$prepare_aim2_validation(too_small),
            "the actual formal budget guard rejects R5 before private plan saving")
    reused_seed <- unit_cfg
    reused_seed$seed <- unit_evidence$search_spec$master_seed
    rejects(scope$prepare_aim2_validation(reused_seed),
            "the actual independent-seed guard rejects the calibration seed before saving")
    check(length(state$save_calls) == 1L && !file.exists(unit_cfg$output_dir),
          "rejected formal budget and reused seed produce no plan or files")

    unit_plan <- list(schema = "unit_test_user_dispatch_NOT_AN_EXECUTABLE_PLAN",
      test_only = TRUE, unit_test = TRUE, input = unit_cfg,
      frozen_design = unit_bundle, calibration_evidence = unit_evidence,
      readiness = unit_readiness, fixture = FALSE, formal_validation_trials = 0L)
    scope$.aim2_validation_user_plan <- function(path, fixture) {
      state$plan_calls[[length(state$plan_calls) + 1L]] <- list(path = path, fixture = fixture)
      check(identical(path, scratch) && identical(fixture, FALSE),
            "primary run requests its main plan route from the existing scratch directory")
      unit_plan
    }
    scope$.aim2_validation_run <- function(plan, resume, progress, fixture) {
      state$run_calls[[length(state$run_calls) + 1L]] <-
        list(plan = plan, resume = resume, progress = progress, fixture = fixture)
      check(identical(plan, unit_plan) && identical(plan$input$seed, unit_cfg$seed) &&
              identical(plan$frozen_design, unit_bundle) &&
              identical(plan$calibration_evidence, unit_evidence) && identical(fixture, FALSE),
            "primary run preserves original evidence, frozen input and independent seed")
      marker
    }
    unit_progress <- function(...) stop("The routing probe must not execute progress callbacks.")
    dispatched <- scope$run_aim2_validation(scratch, resume = TRUE, progress = unit_progress)
    check(identical(dispatched, marker) && length(state$plan_calls) == 1L &&
            length(state$run_calls) == 1L &&
            identical(state$run_calls[[1L]]$resume, TRUE) &&
            identical(state$run_calls[[1L]]$progress, unit_progress),
          "primary run forwards resume and progress only to the private unit dispatcher")
    check(isTRUE(prepared$unit_test) && isTRUE(prepared$test_only) &&
            isTRUE(dispatched$unit_test) && isTRUE(dispatched$test_only) &&
            prepared$formal_validation_trials == 0L && dispatched$formal_validation_trials == 0L &&
            identical(dispatched$formal_ready, FALSE) && calls$count == 0L,
          "successful routing probes remain unit-only with zero formal execution")
    marker
  }
  unit_proof <- private_dispatch_checks()
  check(all(vapply(private_names, function(name) {
    if (private_had[[name]]) {
      exists(name, envir = scope, inherits = FALSE) &&
        identical(get(name, envir = scope, inherits = FALSE), private_originals[[name]])
    } else !exists(name, envir = scope, inherits = FALSE)
  }, logical(1))), "private readiness, save, plan and run bindings are restored")
  check(identical(before_unit_files,
                  tools::md5sum(list.files(scratch, recursive = TRUE, full.names = TRUE))) &&
          identical(unit_proof$test_only, TRUE) && identical(unit_proof$unit_test, TRUE) &&
          unit_proof$formal_validation_trials == 0L,
        "private successful dispatch adds or changes no files and creates no formal evidence")
  check(calls$count == 0L && !length(calls$names) &&
          identical(.Random.seed, original_rng) && identical(RNGkind(), original_kind) &&
          identical(getwd(), scratch),
        "all readiness and private routing checks preserve RNG/cwd with zero guarded calls")
  check(identical(protected_hashes, tools::md5sum(protected_paths)),
        "the entry and saved Calibration evidence remain unchanged")
  cat("Local Validation entry checks passed:", checks,
      "; zero RNG/data/controller calls and zero formal validation executions.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_aim2_local_validation_tests()
