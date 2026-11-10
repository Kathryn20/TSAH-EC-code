# Read/freeze/mutation guards only; no new workflow streams, reservoirs or trials.
# The existing validator's seed-1 component-name exemplar restores caller RNG.
# Run in the staged source tree whose statistical engines match saved local01.

run_aim2_validation_fixture_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Local Validation fixture check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr, label, class = "error") {
    result <- tryCatch({ force(expr); NULL }, error = identity)
    check(inherits(result, class), label)
    invisible(result)
  }
  root <- normalizePath(".", winslash = "/", mustWork = TRUE)
  source_dir <- file.path(root, "results", "aim2_local_calibration", "20261110_local01")
  plan_path <- file.path(source_dir, "calibration_plan.rds")
  search_path <- file.path(source_dir, "workflow", "search_spec.rds")
  rng_path <- file.path(source_dir, "workflow", "rng_schedule.csv")
  check(all(file.exists(c(plan_path, search_path, rng_path))),
        "the explicit saved local Calibration plan, search and schedule exist")
  protected <- sort(list.files(source_dir, recursive = TRUE, full.names = TRUE,
                                all.files = TRUE, no.. = TRUE))
  protected <- protected[!dir.exists(protected)]
  original_hashes <- tools::md5sum(protected)
  scratch <- tempfile("aim2-validation-fixture-test-")
  stopifnot(dir.create(scratch))
  on.exit(unlink(scratch, recursive = TRUE), add = TRUE)
  on.exit(setwd(root), add = TRUE)

  caller_had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  caller_seed <- if (caller_had_seed) get(".Random.seed", envir = .GlobalEnv) else NULL
  caller_kind <- RNGkind()
  on.exit({
    do.call(RNGkind, as.list(caller_kind))
    if (caller_had_seed) assign(".Random.seed", caller_seed, envir = .GlobalEnv)
    else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(list = ".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  set.seed(710061L)
  original_rng <- .Random.seed
  original_kind <- RNGkind()
  scope <- new.env(parent = globalenv())
  source(file.path(root, "user", "aim2_validation.R"), local = scope)
  check(identical(.Random.seed, original_rng) && identical(RNGkind(), original_kind),
        "loading the user entry preserves caller RNG")
  definition_loader <- scope$.aim2_validation_load
  definition_loader(debug = TRUE)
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
  calls$names <- character()
  calls$component_name_exemplars <- 0L
  calls$exemplar_rng_unchanged <- TRUE
  guarded_loader <- function(debug = FALSE) {
    definition_loader(debug = debug)
    for (name in guarded_names) {
      tripwire <- local({
        guarded_name <- name
        function(...) {
          arguments <- list(...)
          if (identical(guarded_name, "make_complete_trial_streams") &&
              length(arguments) == 1L && identical(arguments[[1L]], 1L) &&
              identical(sys.function(sys.parent()),
                get(".validate_complete_trial_component_streams", envir = .GlobalEnv))) {
            before_seed <- get(".Random.seed", envir = .GlobalEnv)
            before_kind <- RNGkind()
            value <- do.call(guarded_originals[[guarded_name]], arguments)
            calls$component_name_exemplars <- calls$component_name_exemplars + 1L
            calls$exemplar_rng_unchanged <- calls$exemplar_rng_unchanged &&
              identical(get(".Random.seed", envir = .GlobalEnv), before_seed) &&
              identical(RNGkind(), before_kind)
            return(value)
          }
          calls$names <- c(calls$names, guarded_name)
          stop("Allocation or execution is outside this fixture test: ", guarded_name,
               call. = FALSE)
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
  guarded_loader(debug = TRUE)

  # Selection is explicit and independent of the prior null winning selection.
  candidate_id <- "candidate-c38c81ddcca7dbff"
  fixture <- scope$make_aim2_validation_fixture(plan_path, candidate_id)
  original_plan <- readRDS(plan_path)
  original_search <- readRDS(search_path)
  original_rule <- original_plan$preparation$candidates[[candidate_id]]$target_rule
  original_schedule <- utils::read.csv(rng_path, stringsAsFactors = FALSE)
  check(identical(fixture$schema, "tsah_local_validation_fixture_v1") &&
          isTRUE(validate_local_validation_fixture(fixture)),
        "the explicit saved candidate creates a valid new-schema fixture")
  check(identical(fixture, scope$make_aim2_validation_fixture(plan_path, candidate_id)),
        "freezing the same explicit candidate is deterministic")
  check(isTRUE(fixture$test_only) && isTRUE(fixture$not_selected) &&
          isTRUE(fixture$not_calibrated) && identical(fixture$origin$selected, FALSE) &&
          identical(fixture$calibration_status, "not_calibrated") &&
          identical(fixture$formal_validation_status, "not_performed") &&
          is.null(fixture$selection),
        "the fixture never manufactures a selected or calibrated production rule")
  check(identical(fixture$origin$candidate_id, candidate_id) &&
          identical(fixture$origin$source_calibration_budget,
                    list(R = 5L, B = 20L, B_boot = 30L)) &&
          identical(fixture$implementation_spec$B, 20L) &&
          identical(fixture$implementation_spec$B_boot, 30L) &&
          identical(fixture$origin$source_calibration_seed, 2026111017L),
        "source R5 and inherited B20/B_boot30 retain the original seed and provenance")
  check(original_plan$input$null_max == .05 &&
          original_plan$input$alternative_min == .80 &&
          original_plan$preparation$config$c0 == .05 &&
          original_plan$preparation$config$c1 == .80,
        "the source plan retains the fixed .05/.80 MC targets used by debug classification")
  check(identical(fixture$target_rule, original_rule) &&
          identical(fixture$target_rule$mapping$x, 21:49) &&
          any(fixture$target_rule$mapping$M == 0L) &&
          fixture$target_rule$mapping$M[fixture$target_rule$mapping$x == 42L] == 155L,
        "all original continuation paths including M=0 remain in the frozen rule")
  check(identical(fixture$design_spec$planning_config, original_rule$config) &&
          identical(fixture$scenario_specs, original_search$scenarios) &&
          identical(fixture$manuscript_commit, original_rule$manuscript_commit),
        "the fixture retains its complete downstream design and H0/H1 scenarios")
  check(identical(fixture$provenance$archived_calibration_source_fingerprints,
                  original_search$source_fingerprints) &&
          identical(fixture$provenance$archived_calibration_runtime,
                    original_search$runtime_environment) &&
          identical(fixture$provenance$calibration_rng_states, original_schedule$rng_state),
        "original source/runtime fingerprints and registered component states remain verbatim")
  binding <- fixture$provenance$engine_source_binding
  check(identical(binding$archived_md5, binding$md5) &&
          all(binding$path %in% fixture$provenance$current_source_fingerprints$path) &&
          identical(fixture$runtime_environment, .batch4_environment()),
        "current engines match original hashes and current adapter/runtime are recorded separately")
  check(!any(c("streams", "shared_reservoirs", "batch", "batches", "data") %in% names(fixture)),
        "the outer fixture copies no patient reservoirs, execution batch or RNG stream objects")
  rejects(scope$make_aim2_validation_fixture(plan_path),
          "an omitted candidate cannot silently choose a first candidate or a winner")
  rejects(scope$make_aim2_validation_fixture(plan_path, "absent-explicit-candidate"),
          "an unknown explicit candidate is rejected")

  # Recompute only the new outer identity/seal; original artifacts stay unchanged.
  reseal <- function(value) {
    payload <- value[setdiff(names(value), c("frozen_design_id", "bundle_signature"))]
    value$frozen_design_id <- paste0("local-validation-fixture-",
      substr(.simulation_signature(payload), 1L, 16L))
    value$bundle_signature <- .simulation_signature(value[setdiff(names(value), "bundle_signature")])
    value
  }
  changed <- fixture
  changed$target_rule$mapping$M[changed$target_rule$mapping$x == 42L] <- 156L
  rejects(validate_local_validation_fixture(reseal(changed)),
          "a re-signed changed complete mapping is not the original explicit candidate")
  for (name in c("B", "B_boot")) {
    changed <- fixture
    changed$implementation_spec[[name]] <- changed$implementation_spec[[name]] + 1L
    rejects(validate_local_validation_fixture(reseal(changed)),
            paste("a new outer seal cannot change the inherited implementation budget:", name))
  }
  changed <- fixture; changed$design_spec$rho_min <- .20
  rejects(validate_local_validation_fixture(reseal(changed)),
          "a re-signed downstream recruitment change is rejected")
  changed <- fixture; changed$origin$selected <- TRUE
  rejects(validate_local_validation_fixture(reseal(changed)),
          "a re-signed origin cannot turn the explicit fixture into a selected rule")
  changed <- fixture; changed$qualification <- "A qualified production calibration winner."
  rejects(validate_local_validation_fixture(reseal(changed)),
          "a re-signed qualification cannot promote the debug fixture")
  changed <- fixture
  changed$provenance$current_source_fingerprints$md5[1L] <- paste(rep("0", 32L), collapse = "")
  rejects(validate_local_validation_fixture(reseal(changed)),
          "a re-signed current source fingerprint change is rejected")
  changed <- fixture
  changed$provenance$engine_source_binding$archived_md5[1L] <- paste(rep("0", 32L), collapse = "")
  rejects(validate_local_validation_fixture(reseal(changed)),
          "a re-signed original-to-current engine binding change is rejected")
  rejects(validate_frozen_validation_bundle(fixture, mode = "formal_validation"),
          "the unchanged production validator rejects the new fixture in formal mode")
  rejects(validate_frozen_validation_bundle(fixture),
          "the archived fixture validator retains its original schema boundary")
  rejects(validate_local_validation_fixture(fixture, mode = "formal_validation"),
          "the new fixture validator rejects formal mode explicitly")

  primary_path <- file.path(scratch, "fixture-cannot-enter-primary")
  primary <- scope$aim2_validation_config(primary_path, seed = 2026111041L,
    frozen_design = fixture, R_validation = 5L)
  stopped <- rejects(scope$prepare_aim2_validation(primary),
    "the primary entry stops an explicit fixture before allocation", "tsah_validation_not_ready")
  output <- scope$read_aim2_validation(primary_path)
  check(identical(output$formal_ready, FALSE) && is.null(output$selected_candidate_id) &&
          identical(output$formal_validation_status, "not_performed") &&
          output$formal_validation_trials == 0L && output$debug_trials == 0L &&
          identical(output$streams_allocated, FALSE) &&
          identical(output$patient_data_generated, FALSE) &&
          identical(stopped$readiness$stage, "pre_rng_pre_data"),
        "the stopped primary audit records no qualified winner, patients, streams or trials")
  check(!any(grepl("rng_(schedule|streams)[.]csv$|validation(_user)?_plan[.]rds$|checkpoint[.]rds$",
                  list.files(primary_path, recursive = TRUE))),
        "the stopped primary audit contains no execution plan or RNG schedule")

  capped <- scope$aim2_validation_config(file.path(scratch, "debug-R21"),
    seed = 2026111041L, frozen_design = fixture, R_validation = 21L)
  rejects(scope$prepare_aim2_validation_debug(capped),
          "R21 is rejected by the separate fixture-debug preparation cap")
  reused <- scope$aim2_validation_config(file.path(scratch, "debug-reused-seed"),
    seed = fixture$origin$source_calibration_seed, frozen_design = fixture, R_validation = 5L)
  rejects(scope$prepare_aim2_validation_debug(reused),
          "reusing the original calibration seed is rejected before plan saving")
  check(!file.exists(capped$output_dir) && !file.exists(reused$output_dir),
        "invalid fixture-debug budgets and seeds create no preparation directories")
  check(calls$component_name_exemplars > 0L && isTRUE(calls$exemplar_rng_unchanged),
        "only seed-1 component-name validation exemplars are delegated and each restores caller RNG")
  check(!length(calls$names) && identical(.Random.seed, original_rng) &&
          identical(RNGkind(), original_kind) && identical(getwd(), root),
        "all fixture checks preserve RNG and invoke no workflow scheduler, reservoir, patient or trial function")
  check(identical(original_hashes, tools::md5sum(protected)),
        "every saved source-run artifact remains byte-for-byte unchanged")
  cat("Local Validation fixture checks passed:", checks,
      ";", calls$component_name_exemplars,
      "restored seed-1 validation exemplars; zero workflow allocation/data/controller calls,",
      "zero new trials and zero formal validation.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_aim2_validation_fixture_tests()
