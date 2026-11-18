# Prospective R=4000 validation-budget amendment for the sealed b5ae76e engine.
# Calibration artifacts and any existing R=5000 plan are read-only inputs.
# Public loader returns a private engine with a fixed, documented budget.

load_validation_budget_engine <- local({
  module <- NULL
  for (frame in rev(sys.frames())) {
    for (name in c("ofile", "file")) {
      candidate <- frame[[name]]
      if (is.character(candidate) && length(candidate) == 1L && !is.na(candidate) &&
          basename(candidate) == "budget_amendment.R" && file.exists(candidate)) {
        module <- normalizePath(candidate, mustWork = TRUE)
        break
      }
    }
    if (!is.null(module)) break
  }
  if (is.null(module)) stop("Source the saved budget_amendment.R module.", call. = FALSE)

  function(amendment_file) {
    if (!requireNamespace("tsahec", quietly = TRUE)) {
      stop("Load the accepted b5ae76e tsahec installation.", call. = FALSE)
    }
    ns <- asNamespace("tsahec")
    if (!identical(ns$.tsahec_package_provenance()$source_commit,
                   "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51")) {
      stop("The amendment requires the original b5ae76e package.", call. = FALSE)
    }
    ns$tsah_source_files("package")
    if (!is.character(amendment_file) || length(amendment_file) != 1L ||
        is.na(amendment_file) || !file.exists(amendment_file)) {
      stop("Supply the authoritative amendment RDS file.", call. = FALSE)
    }
    amendment_file <- normalizePath(amendment_file, mustWork = TRUE)
    amendment <- readRDS(amendment_file)
    required <- c("schema", "before_execution", "original_budget", "amended_budget", "MC",
      "original_plan_path", "original_plan_md5", "original_plan_signature",
      "original_output_dir", "original_master_seed", "calibration_id",
      "selected_candidate_id", "frozen_design_id", "evidence_signature", "bundle_signature", "manuscript_commit",
      "new_seed", "new_review_dir", "adapter_path", "adapter_md5", "amendment_signature",
      "calibration_evidence_path", "calibration_evidence_md5", "frozen_bundle_path",
      "frozen_bundle_md5", "original_plan_status", "searched_roots")
    if (!is.list(amendment) || anyDuplicated(names(amendment)) ||
        !setequal(names(amendment), required) ||
        !identical(amendment$schema, "tsahec_validation_budget_amendment_v2") ||
        !identical(amendment$before_execution, TRUE) ||
        !identical(amendment$amendment_signature, ns$.simulation_signature(
          amendment[setdiff(names(amendment), "amendment_signature")]))) {
      stop("The prospective validation-budget amendment is missing or changed.", call. = FALSE)
    }
    original_budget <- list(R = 5000L, B = 1000L, B_boot = 1000L)
    amended_budget <- list(R = 4000L, B = 1000L, B_boot = 1000L)
    mc_names <- names(amendment$MC)
    if (!identical(amendment$original_budget, original_budget) ||
        !identical(amendment$amended_budget, amended_budget) ||
        !is.list(amendment$MC) || anyDuplicated(mc_names) ||
        !setequal(mc_names, c("c0", "c1", "confidence")) ||
        !identical(amendment$MC$c0, .05) || !identical(amendment$MC$c1, .80) ||
        !identical(amendment$MC$confidence, .95)) {
      stop("This amendment supports only R=5000 to R=4000 with the original MC criteria.",
           call. = FALSE)
    }
    paths <- c("calibration_evidence_path", "frozen_bundle_path", "new_review_dir", "adapter_path")
    if (identical(amendment$original_plan_status, "verified_unused")) {
      paths <- c(paths, "original_plan_path")
    } else if (identical(amendment$original_plan_status, "not_found")) {
      absent <- c("original_plan_path", "original_plan_md5", "original_plan_signature",
                  "original_output_dir", "original_master_seed")
      if (!all(vapply(amendment[absent], is.null, logical(1)))) {
        stop("An absent original validation plan must have explicit NULL references.", call. = FALSE)
      }
    } else {
      stop("Unknown original validation-plan status.", call. = FALSE)
    }
    if (!is.character(amendment$searched_roots) || !length(amendment$searched_roots) ||
        anyNA(amendment$searched_roots) || any(!dir.exists(amendment$searched_roots))) {
      stop("Record the existing directories searched for prior validation plans.", call. = FALSE)
    }
    for (name in paths) {
      path <- amendment[[name]]
      if (!is.character(path) || length(path) != 1L || is.na(path) ||
          !startsWith(path, "/") || !file.exists(path) ||
          !identical(path, normalizePath(path, mustWork = TRUE))) {
        stop("Amendment path is missing or noncanonical: ", name, call. = FALSE)
      }
    }
    if (!identical(amendment$adapter_md5, unname(tools::md5sum(amendment$adapter_path))) ||
        !identical(amendment$adapter_md5, unname(tools::md5sum(module))) ||
        !identical(amendment$calibration_evidence_md5,
                   unname(tools::md5sum(amendment$calibration_evidence_path))) ||
        !identical(amendment$frozen_bundle_md5,
                   unname(tools::md5sum(amendment$frozen_bundle_path)))) {
      stop("The amendment adapter or original calibration artifacts changed.", call. = FALSE)
    }
    evidence <- readRDS(amendment$calibration_evidence_path)
    bundle <- readRDS(amendment$frozen_bundle_path)
    ns$.validate_frozen_calibrated_bundle(bundle)
    readiness <- ns$check_validation_readiness(evidence$selection, bundle, evidence)
    new_seed <- ns$.simulation_count(amendment$new_seed, "new_seed", 1L)
    if (!isTRUE(readiness$ready) ||
        !identical(evidence$status, "completed_with_winner") ||
        !identical(evidence$mode, "formal_calibration") || !identical(evidence$test_only, FALSE) ||
        !identical(amendment$calibration_id, bundle$calibration_id) ||
        !identical(amendment$calibration_id, evidence$calibration_id) ||
        !identical(amendment$selected_candidate_id, evidence$selected_candidate_id) ||
        !identical(amendment$selected_candidate_id, bundle$selection$selected_candidate_id) ||
        !identical(amendment$selected_candidate_id, "candidate-2d3d32b16232d272") ||
        !identical(amendment$frozen_design_id, bundle$frozen_design_id) ||
        !identical(amendment$evidence_signature, bundle$evidence_signature) ||
        !identical(amendment$evidence_signature, evidence$integrity_signature) ||
        !identical(amendment$bundle_signature, bundle$bundle_signature) ||
        !identical(amendment$manuscript_commit, bundle$manuscript_commit) ||
        !identical(bundle$implementation_spec$B, 1000L) ||
        !identical(bundle$implementation_spec$B_boot, 1000L) ||
        new_seed == evidence$search_spec$master_seed) {
      stop("The amendment must bind the genuine calibration winner, frozen procedure and fresh seed.",
           call. = FALSE)
    }
    if (identical(amendment$original_plan_status, "verified_unused")) {
      if (!identical(amendment$original_plan_md5,
                     unname(tools::md5sum(amendment$original_plan_path)))) {
        stop("The original validation plan changed.", call. = FALSE)
      }
      original <- readRDS(amendment$original_plan_path)
      ns$.validate_independent_validation_plan(original)
      if (!identical(original$budget, original_budget) ||
          !identical(amendment$original_plan_signature, original$validation_plan_signature) ||
          !identical(amendment$original_output_dir, original$output_dir) ||
          !identical(amendment$original_master_seed, original$master_seed) ||
          !identical(original$frozen_bundle, bundle) ||
          !identical(original$calibration_evidence, evidence) ||
          file.exists(original$output_dir) || new_seed == original$master_seed) {
        stop("A discovered original validation plan must be unchanged and unstarted.", call. = FALSE)
      }
    }
    scope <- new.env(parent = ns)
    bind <- function(name, value) {
      environment(value) <- scope
      assign(name, value, envir = scope)
    }
    scope$.amendment <- amendment
    scope$.amendment_file <- amendment_file
    scope$.amendment_sources <- sort(c(amendment_file, amendment$adapter_path))
    scope$.original_validation_plan <- list(frozen_bundle = bundle, calibration_evidence = evidence)
    scope$.legacy_budget <- ns$.production_budget
    scope$.legacy_aim1_sources <- ns$.aim1_sources
    scope$check_validation_readiness <- ns$check_validation_readiness

    bind(".production_budget", function(budget, formal = FALSE, purpose = "calibration") {
      if (!isTRUE(formal) || !identical(purpose, "validation")) {
        return(.legacy_budget(budget, formal, purpose))
      }
      value <- .legacy_budget(budget, formal = FALSE, purpose = purpose)
      if (!identical(value, .amendment$amended_budget)) {
        stop("Formal validation must use the sealed R=4000 budget amendment.", call. = FALSE)
      }
      value
    })
    bind(".budget_check_plan", function(plan) {
      original <- .original_validation_plan
      wanted <- file.path(.amendment$new_review_dir, "workflow")
      if (!identical(plan$budget, .amendment$amended_budget) ||
          !identical(plan$master_seed, .amendment$new_seed) ||
          !identical(plan$output_dir, wanted) ||
          !identical(plan$frozen_bundle, original$frozen_bundle) ||
          !identical(plan$calibration_evidence, original$calibration_evidence) ||
          !all(.amendment_sources %in% plan$source_fingerprints$path)) {
        stop("Validation plan differs from its explicit prospective budget amendment.",
             call. = FALSE)
      }
      invisible(TRUE)
    })
    bind(".budget_original_validate", ns$.validate_independent_validation_plan)
    bind(".budget_original_prepare_batch", ns$prepare_trial_batch)
    # Named H0/H1 rbind adds display-only row names. Canonicalize them before
    # sealing the plan; retain every state, column, type and row in its order.
    bind("prepare_trial_batch", function(...) {
      batch <- .budget_original_prepare_batch(...)
      .batch4_validate(batch)
      context <- batch$production_context
      if (!identical(context$purpose, "validation") ||
          !identical(context$mode, "formal_validation") ||
          !identical(context$test_only, FALSE) ||
          !identical(context$budget, .amendment$amended_budget)) {
        stop("The amended batch requires its formal validation context.", call. = FALSE)
      }
      schedule <- batch$rng_schedule
      rownames(schedule) <- NULL
      if (!identical(schedule, context$rng_schedule)) {
        stop("Validation batch schedule differs beyond row names.", call. = FALSE)
      }
      batch$rng_schedule <- schedule
      batch$batch_signature <- NULL
      batch$batch_signature <- .simulation_signature(batch)
      .batch4_validate(batch)
      batch
    })
    bind(".validate_independent_validation_plan", function(plan, verify_sources = TRUE) {
      .budget_check_plan(plan)
      .budget_original_validate(plan, verify_sources)
    })
    bind(".budget_original_make", ns$make_independent_validation_plan)
    bind("make_independent_validation_plan", function(calibration_evidence, frozen_bundle,
        R, master_seed, validation_id, output_dir, prior_rng_schedule_files = NULL,
        source_files = sort(tsah_source_files("production"))) {
      evidence <- if (is.character(calibration_evidence)) readRDS(calibration_evidence) else calibration_evidence
      if (!identical(evidence, .original_validation_plan$calibration_evidence) ||
          !identical(frozen_bundle, .original_validation_plan$frozen_bundle) ||
          !identical(as.integer(R), 4000L) ||
          !identical(as.integer(master_seed), .amendment$new_seed) ||
          !identical(output_dir, file.path(.amendment$new_review_dir, "workflow"))) {
        stop("Supply the original winner/evidence and the amended validation inputs.", call. = FALSE)
      }
      sources <- sort(unique(c(source_files, tsah_source_files("production"), .amendment_sources)))
      .budget_original_make(evidence, frozen_bundle, R, master_seed, validation_id, output_dir,
                            prior_rng_schedule_files, sources)
    })
    copied <- c(".run_validation_dispatch", "run_independent_validation", "read_independent_validation",
      ".aim1_read_validated_handoff", "prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate")
    for (name in copied) bind(name, get(name, envir = ns, inherits = FALSE))
    bind(".aim1_sources", function() sort(unique(c(.legacy_aim1_sources(), .amendment_sources))))
    lockEnvironment(scope, bindings = TRUE)
    scope
  }
})
