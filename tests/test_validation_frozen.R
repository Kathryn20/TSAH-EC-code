# Pure handoff/readiness tests. No patient generation or random-trial calls.
source("R/load_simulation_pilots.R", local = FALSE)
source("R/validation/validation_frozen.R", local = FALSE)

run_validation_frozen_tests <- function() {
  checks <- 0L
  check <- function(x, label) {
    checks <<- checks + 1L
    if (!isTRUE(x)) stop("Validation-frozen check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) {
    error <- tryCatch({force(expr); NULL}, error = identity)
    inherits(error, "error") && !inherits(error, "tsah_numerical_failure")
  }
  search_path <- "results/batch5_debug/20261026_batch5/search_spec.rds"
  selection_path <- "results/batch5_debug/20261026_batch5/selection.json"
  original_hashes <- tools::md5sum(c(search_path, selection_path))
  set.seed(81229L); seed <- .Random.seed; kind <- RNGkind()
  # Any hidden preparation of new coefficients, samples or streams must fail.
  names <- c("set.seed", "make_complete_trial_streams", "generate_stage1_cohort",
    "generate_stage2_baselines", "prepare_simulation_scenario", "calibrate_prototype_truth")
  saved <- lapply(names, function(name) get(name, envir = .GlobalEnv, inherits = TRUE))
  had <- vapply(names, exists, logical(1), envir = .GlobalEnv, inherits = FALSE)
  on.exit({
    for (i in seq_along(names)) {
      if (had[i]) assign(names[i], saved[[i]], envir = .GlobalEnv)
      else if (exists(names[i], envir = .GlobalEnv, inherits = FALSE)) rm(list = names[i], envir = .GlobalEnv)
    }
  }, add = TRUE)
  trap_calls <- 0L
  trap <- function(...) { trap_calls <<- trap_calls + 1L; stop("Unexpected RNG/data generation") }
  for (name in names) assign(name, trap, envir = .GlobalEnv)

  ready <- check_validation_readiness(selection_path)
  check(identical(ready$status, "not_ready_no_selected_rule") && !ready$ready,
        "actual null selection blocks formal entry")
  check(ready$formal_trials_executed == 0L && ready$formal_trials_planned == 0L &&
          ready$stage == "pre_rng_pre_data", "formal zero-trial pre-RNG state")
  check(identical(check_validation_readiness(NULL)$status, "not_ready_no_selected_rule"),
        "absent selection cannot acquire a rule")
  claimed <- list(selected_candidate_id = NULL, calibration_status = "calibrated", admissible = TRUE)
  check(!check_validation_readiness(claimed)$ready, "passed flags cannot replace null winner")
  for (bad in list(list(), 1, data.frame(selected_candidate_id = "A"),
                   list(selected_candidate_id = NA_character_),
                   list(selected_candidate_id = c("A", "B")),
                   list(selected_candidate_id = character()))) {
    check(rejects(check_validation_readiness(bad)), "malformed selection rejected")
  }
  fake_debug <- list(selected_candidate_id = "A", mode = "calibration_debug",
    test_only = TRUE, calibration_status = "not_calibrated")
  check(check_validation_readiness(fake_debug)$status == "not_ready_debug_only_calibration_source",
        "debug positive ID is not a production handoff")
  formal_claim <- list(selected_candidate_id = "A", mode = "formal_calibration",
    test_only = FALSE, not_calibrated = FALSE, calibration_status = "calibrated", admissible = TRUE)
  pending <- check_validation_readiness(formal_claim)
  check(!pending$ready && pending$status == "not_ready_formal_calibration_handoff_unavailable",
        "manual production claims cannot connect an absent producer")
  check(length(pending$missing_handoff_fields) > 0L && length(pending$dependencies) == 2L,
        "formal missing contract and dependencies explicit")
  contract <- validation_handoff_contract()
  evidence <- setNames(as.list(rep(TRUE, length(contract$required_calibration_evidence))),
                       contract$required_calibration_evidence)
  check(!check_validation_readiness(formal_claim, calibration_evidence = evidence)$ready,
        "a fully named but manually asserted evidence list remains ineligible")
  check(!contract$production_handoff_connected &&
      "independent_validation_not_yet_required_to_have_passed" %in% contract$requirements,
      "contract avoids requiring prior validation success")

  bundle <- make_validation_debug_fixture(orchestration_source_files = "R/validation/validation_frozen.R")
  check(isTRUE(validate_frozen_validation_bundle(bundle)), "debug fixture freezes and validates")
  check(bundle$test_only && bundle$not_selected && bundle$not_calibrated &&
        bundle$formal_validation_status == "not_performed", "debug statuses are immutable")
  check(bundle$origin$kind == "manuscript_illustration_workflow_fixture" &&
        !bundle$origin$selected && bundle$origin$eta == .93 && bundle$origin$theta_U == .35,
        "pair fixed before any validation data")
  check(bundle$implementation_spec$B == 50L && bundle$implementation_spec$B_boot == 100L,
        "planning and inference budgets bind to fixture")
  check(identical(bundle$target_rule$mapping$x, 29:44) &&
        identical(bundle$target_rule$mapping$M, c(0L,0L,0L,189L,rep(140L,12L))),
        "all continuation paths and zeros retained")
  check(bundle$target_rule$calibration_status == "not_calibrated" &&
        is.na(bundle$target_rule$admissible), "computational map not upgraded")
  check(!any(c("data", "streams", "shared_reservoirs", "batches") %in% names(bundle)),
        "no historical patients or random streams copied into bundle")
  old <- readRDS(search_path)
  check(identical(bundle$scenario_specs, old$scenarios), "only fixed scenario constants/truth reused")
  check(identical(bundle$provenance$archived_calibration_source_fingerprints,
                  old$source_fingerprints), "old source provenance remains verbatim")
  check(nrow(bundle$provenance$engine_source_fingerprints) == 13L &&
        nrow(bundle$provenance$orchestration_source_fingerprints) == 1L,
        "engine and wrapper provenance separated")
  check(identical(bundle, make_validation_debug_fixture(
          orchestration_source_files = "R/validation/validation_frozen.R")), "deterministic freeze creates same identity")
  check(check_validation_readiness(formal_claim, bundle)$status == "not_ready_debug_only_frozen_bundle",
        "debug frozen bundle cannot enter formal validation")
  check(rejects(validate_frozen_validation_bundle(bundle, mode = "formal_validation")),
        "formal mode cannot consume fixture")
  check(rejects(validate_frozen_validation_bundle(bundle, verify_sources = NA)),
        "source verification control is explicit")
  for (name in c("target_rule", "design_spec", "scenario_specs", "implementation_spec", "provenance")) {
    changed <- bundle; changed[[name]] <- NULL
    check(rejects(validate_frozen_validation_bundle(changed)), "missing frozen component rejected")
  }
  changed <- bundle; changed$frozen_design_id <- "other"
  check(rejects(validate_frozen_validation_bundle(changed)), "wrong frozen identity rejected")
  changed <- bundle; changed$design_spec$kappa <- .4
  check(rejects(validate_frozen_validation_bundle(changed)), "changed downstream design rejected")
  reseal <- function(x) {
    payload <- x[setdiff(names(x), c("frozen_design_id", "bundle_signature"))]
    x$frozen_design_id <- paste0("validation-fixture-", substr(.simulation_signature(payload), 1L, 16L))
    x$bundle_signature <- .simulation_signature(x[setdiff(names(x), "bundle_signature")])
    x
  }
  changed <- bundle; changed$implementation_spec$B <- 51L
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "resealing cannot silently change planning algorithm")
  changed <- bundle; changed$implementation_spec$B_boot <- 50L
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "resealing cannot downshift inference budget")
  changed <- bundle; changed$origin$selected <- TRUE
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "resealing cannot promote fixture to selected rule")
  changed <- bundle; changed$formal_validation_status <- "passing"
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "debug bundle cannot acquire formal passing")
  changed <- bundle; changed$target_rule$calibration_status <- "calibrated"
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "inner planning-map certificate not relabelled")
  changed <- bundle; changed$scenario_specs$H0$truth$betaT <- .1
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "changed scenario truth rejected")
  changed <- bundle; changed$design_spec$source_model <- "oracle"
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "source-model method cannot change")
  changed <- bundle; changed$design_spec$alpha_star <- .10
  check(rejects(validate_frozen_validation_bundle(reseal(changed))), "nominal analysis level cannot change")
  check(rejects(make_validation_debug_fixture(engine_source_files = .validation_engine_source_paths()[-1L],
       orchestration_source_files = "R/validation/validation_frozen.R")), "required engine source cannot be omitted")
  saved_fingerprint <- trial_batch_source_fingerprints
  assign("trial_batch_source_fingerprints", function(paths) {
    out <- saved_fingerprint(paths); out$md5[1L] <- paste(rep("0",32L),collapse = ""); out
  }, envir = .GlobalEnv)
  drift <- tryCatch(rejects(validate_frozen_validation_bundle(bundle)),
                    finally = assign("trial_batch_source_fingerprints", saved_fingerprint, envir = .GlobalEnv))
  check(drift, "live source drift stops before any data")
  check(isTRUE(validate_frozen_validation_bundle(bundle, verify_sources = FALSE)),
        "historical bundle can be structurally inspected without restamping sources")
  check(trap_calls == 0L, "readiness and freeze never allocate RNG or generate samples")
  check(identical(seed, .Random.seed) && identical(kind, RNGkind()), "caller RNG exactly unchanged")
  check(identical(original_hashes, tools::md5sum(c(search_path, selection_path))),
        "original calibration artifacts are not modified")
  cat("Validation-frozen checks passed:", checks, "; no RNG or patient generation.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_validation_frozen_tests()
