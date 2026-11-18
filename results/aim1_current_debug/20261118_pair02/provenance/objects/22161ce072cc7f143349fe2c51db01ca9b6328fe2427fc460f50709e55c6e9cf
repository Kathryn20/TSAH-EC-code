# Evidence production and independent recomputation for the prespecified search.
# Source: manuscript 3862145 Section 4.2 / Supplement S2. No RNG or trial calls.

.handoff_flag <- function(x, name) {
  if (!is.logical(x) || length(x) != 1L || is.na(x))
    stop(name, " must be explicit TRUE/FALSE.", call. = FALSE)
  x
}

# Purpose: share unchanged CP/enrollment/ranking arithmetic across execution modes.
# Input: all requested records, candidate metadata, completion flag. Output: pure
# recomputed assessment and selection; this object is never a formal certificate.
.calibration_handoff_selection_core <- function(records, metadata, execution_complete,
                                                c0 = .05, c1 = .80, confidence = .95) {
  .handoff_flag(execution_complete, "execution_complete")
  if (!is.data.frame(metadata) || !is.data.frame(records))
    stop("Records and metadata must be data frames.", call. = FALSE)
  if (!nrow(metadata)) {
    if (nrow(records)) stop("No shortlisted rule can have trial records.", call. = FALSE)
    return(list(assessment = data.frame(), selection = list(
      status = if (execution_complete) "no_candidate_advanced" else "incomplete_execution",
      selected_candidate_id = NULL, selected_summary = NULL, ranking = data.frame(),
      search_complete = execution_complete, test_only = TRUE,
      calibration_status = "not_calibrated", validation_status = "not_performed")))
  }
  assessment <- assess_hybrid_candidates(records, metadata, c0, c1, confidence,
                                        search_complete = execution_complete)
  selection <- select_hybrid_rule(assessment, search_complete = execution_complete,
                                  mode = "calibration_debug")
  list(assessment = assessment, selection = selection)
}

.handoff_metadata <- function(search) {
  ids <- search$preparation$shortlist_ids
  table <- search$preparation$candidate_table
  if (!length(ids)) return(table[FALSE, , drop = FALSE])
  out <- table[match(ids, table$candidate_id), , drop = FALSE]
  if (anyNA(out$candidate_id) || anyDuplicated(ids))
    stop("The declared shortlist is inconsistent.", call. = FALSE)
  rownames(out) <- NULL
  out
}

# Bind every requested slot to the original sealed task, including failed/pending
# rows; no complete-case deletion and no replacement of missing trials by zeros.
.validate_handoff_records <- function(search, records) {
  if (!is.data.frame(records) || anyDuplicated(names(records)))
    stop("Supply all requested trial rows with unique columns.", call. = FALSE)
  tasks <- lapply(search$batches, function(batch) batch$tasks)
  tasks <- if (length(tasks)) do.call(rbind, tasks) else data.frame()
  if (!nrow(tasks)) {
    if (nrow(records)) stop("Records exist without declared tasks.", call. = FALSE)
    return(invisible(TRUE))
  }
  required <- c("task_id", "candidate_id", "rule_id", "scenario_id", "replicate_id",
                "phase", "profile_id", "search_signature", "status", "B", "B_boot")
  if (!all(required %in% names(records)) || !all(required[-9L] %in% names(tasks)) ||
      anyNA(records$task_id) || anyDuplicated(records$task_id) ||
      nrow(records) != nrow(tasks) || !setequal(records$task_id, tasks$task_id))
    stop("Evidence must retain every original requested task exactly once.", call. = FALSE)
  index <- match(tasks$task_id, records$task_id)
  for (name in setdiff(required, "status")) {
    if (!identical(as.character(records[[name]][index]), as.character(tasks[[name]])))
      stop("Record identity differs from sealed task: ", name, call. = FALSE)
  }
  if (anyNA(records$status) || any(!records$status %in%
      c("completed", "failed", "not_started", "pending", "running")))
    stop("Invalid requested-task execution status.", call. = FALSE)
  for (id in search$preparation$shortlist_ids) for (scenario in c("H0", "H1")) {
    g <- records[records$candidate_id == id & records$scenario_id == scenario, , drop = FALSE]
    if (nrow(g) != search$budget$R || !setequal(g$replicate_id, seq_len(search$budget$R)))
      stop("Requested calibration denominator differs from sealed budget.", call. = FALSE)
  }
  completed <- which(records$status == "completed")
  fields <- c("x", "M", "n_s", "n_e", "n_cc", "n_new", "stage2_started",
              "phi_pos", "phi2", "stage1_positive", "stage2_positive")
  if (length(completed) && !all(fields %in% names(records)))
    stop("Completed records lack gate, mapping, decisions or enrollment.", call. = FALSE)
  for (i in completed) {
    r <- records[i, , drop = FALSE]
    cfg <- search$preparation$config
    if (!is.finite(r$x) || r$x != floor(r$x) || r$x < 0 || r$x > cfg$n_S ||
        r$n_s != cfg$n_S || !is.finite(r$n_e) || !is.finite(r$n_cc) ||
        !is.finite(r$n_new) || r$n_new != r$n_s + r$n_e + r$n_cc)
      stop("Invalid Stage 1 or actual new-enrollment accounting.", call. = FALSE)
    early <- r$x >= cfg$r_U
    continuation <- r$x > cfg$r_L && r$x < cfg$r_U
    rule <- search$preparation$candidates[[r$candidate_id]]$target_rule
    m <- if (continuation) rule$mapping$M[match(r$x, rule$mapping$x)] else 0L
    started <- continuation && m > 0L
    if (!identical(as.logical(r$stage2_started), started) ||
        r$stage1_positive != as.integer(early) ||
        (!continuation && !is.na(r$M)) || (continuation && (is.na(r$M) || r$M != m)) ||
        (!started && (r$n_e != 0L || r$n_cc != 0L || !is.na(r$phi2) ||
                      r$stage2_positive != 0L)) ||
        (started && (r$n_e != m || r$n_cc < 0L || r$n_cc > m ||
                     !r$phi2 %in% c(0, 1) || r$stage2_positive != r$phi2)) ||
        r$phi_pos != as.integer(early || (started && r$phi2 == 1L)))
      stop("Gate, mapping, Stage 2 decision or enrollment differs from the sealed rule.", call. = FALSE)
  }
  if (!isTRUE(search$unit_test) && length(completed)) {
    fields <- c("execution_origin", "execution_context_signature", "kernel_record_signature",
                "kernel_run_type", "calibration_id", "test_mode")
    if (!all(fields %in% names(records)))
      stop("Completed production records lack their runtime evidence.", call. = FALSE)
    g <- records[completed, , drop = FALSE]
    if (anyNA(g$execution_origin) || any(g$execution_origin != "production_runtime_fresh_trial") ||
        anyNA(g$calibration_id) || any(g$calibration_id != search$calibration_id) ||
        anyNA(g$test_mode) || any(g$test_mode) ||
        anyNA(g$kernel_run_type) || any(g$kernel_run_type != "single_complete_trial_debug") ||
        anyNA(g$kernel_record_signature) || any(!nzchar(g$kernel_record_signature)) ||
        any(grepl("unit_test", g$profile_id, fixed = TRUE)))
      stop("Evidence requires fresh production execution, not historical or unit fixtures.", call. = FALSE)
    # One immutable context per candidate; its full reservoir bank need not be
    # serialized again for every completed record.
    context_signatures <- vapply(unique(g$candidate_id), function(id) {
      .simulation_signature(search$batches[[id]]$production_context)
    }, character(1))
    for (i in completed) {
      expected <- context_signatures[[records$candidate_id[i]]]
      if (!identical(records$execution_context_signature[i], expected))
        stop("Completed record does not match its sealed production execution context.", call. = FALSE)
    }
  }
  invisible(TRUE)
}

.handoff_selection <- function(search, records, execution_complete) {
  cfg <- search$preparation$config
  core <- .calibration_handoff_selection_core(records, .handoff_metadata(search),
    execution_complete, cfg$c0, cfg$c1, .95)
  actual_complete <- execution_complete && (!nrow(records) || all(records$status == "completed"))
  formal <- identical(search$mode, "formal_calibration") && !search$unit_test && !search$test_only
  selected <- core$selection$selected_candidate_id
  status <- if (!actual_complete) "incomplete_execution" else if (!length(search$preparation$shortlist_ids)) {
    "no_candidate_advanced"
  } else if (is.null(selected)) {
    "no_admissible_design"
  } else "completed_with_winner"
  selection <- core$selection
  selection$status <- status
  selection$mode <- search$mode
  selection$calibration_id <- search$calibration_id
  selection$search_signature <- search$search_signature
  selection$test_only <- !formal
  selection$not_calibrated <- !(formal && !is.null(selected))
  selection$calibration_status <- if (!formal) "not_calibrated" else if (!actual_complete) {
    "incomplete_execution"
  } else if (is.null(selected)) status else "calibrated"
  selection$validation_status <- "not_performed"
  selection$reason <- if (!actual_complete) "requested_search_not_fully_executed" else if (is.null(selected)) {
    if (nrow(core$assessment)) "no_candidate_met_MC_and_enrollment_criteria" else "no_candidate_advanced"
  } else if (formal) "prespecified_formal_calibration_winner" else "unit_or_debug_winner_not_formal"
  selection$interpretation <- if (formal && !is.null(selected)) {
    "Prespecified full-hybrid calibration winner; independent validation has not been performed."
  } else if (!formal) "Workflow/unit output only; not formal calibration evidence." else {
    "No admissible winner is available for independent validation."
  }
  list(assessment = core$assessment, selection = selection, complete = actual_complete)
}

# Purpose: produce a self-contained, recomputable calibration handoff artifact.
# Inputs: sealed production search, ALL requested records, completion state.
# Output: evidence with raw records/search, assessments/ranking, sources and hash;
# debug/unit provenance remains permanent. No selected ID may be supplied by hand.
make_calibration_evidence <- function(search_spec, records, execution_complete, mode = NULL) {
  .handoff_flag(execution_complete, "execution_complete")
  if (!exists(".validate_production_calibration_search", mode = "function"))
    stop("Load the production search validator before producing evidence.", call. = FALSE)
  .validate_production_calibration_search(search_spec, verify_sources = TRUE)
  if (!is.null(mode) && !identical(mode, search_spec$mode))
    stop("Evidence mode cannot differ from the sealed search.", call. = FALSE)
  .validate_handoff_records(search_spec, records)
  recomputed <- .handoff_selection(search_spec, records, execution_complete)
  payload <- list(schema = "tsah_calibration_evidence_v1", calibration_id = search_spec$calibration_id,
    mode = search_spec$mode, status = recomputed$selection$status, search_complete = recomputed$complete,
    requested_execution_complete = execution_complete,
    selected_candidate_id = recomputed$selection$selected_candidate_id,
    selection_provenance = list(producer = "make_calibration_evidence_v1",
      selection_rule = "H1_enrollment_then_minus_pi1_then_maxM_meanM_eta_thetaU_unrounded",
      search_signature = search_spec$search_signature,
      prespecified_budget = search_spec$budget),
    search_spec = search_spec, requested_trial_records = records,
    candidate_assessments = recomputed$assessment,
    ranking = recomputed$selection$ranking, selection = recomputed$selection,
    source_fingerprints = search_spec$source_fingerprints,
    test_only = recomputed$selection$test_only,
    calibration_status = recomputed$selection$calibration_status,
    validation_status = "not_performed")
  payload$integrity_signature <- .simulation_signature(payload)
  payload
}

.freeze_calibration_evidence_winner <- function(evidence) {
  selected <- evidence$selected_candidate_id
  if (is.null(selected)) return(NULL)
  search <- evidence$search_spec
  candidate <- search$preparation$candidates[[selected]]
  if (is.null(candidate)) stop("Winner is absent from the prespecified candidate set.", call. = FALSE)
  rule <- candidate$target_rule
  design <- search$base_design_spec
  design$planning_config <- rule$config
  implementation <- .validation_implementation_spec(design)
  implementation$B <- as.integer(search$budget$B)
  implementation$B_boot <- as.integer(search$budget$B_boot)
  payload <- list(schema = "tsah_frozen_calibrated_design_v1",
    mode = if (evidence$test_only) "validation_handoff_debug" else "formal_validation",
    manuscript_commit = rule$manuscript_commit, target_rule = rule, design_spec = design,
    scenario_specs = search$scenarios, implementation_spec = implementation,
    source_fingerprints = search$source_fingerprints,
    engine_source_fingerprints = search$engine_source_fingerprints,
    orchestration_source_fingerprints = search$orchestration_source_fingerprints,
    runtime_environment = search$runtime_environment,
    calibration_id = evidence$calibration_id, evidence_signature = evidence$integrity_signature,
    selection = evidence$selection,
    provenance = list(calibration_search_signature = search$search_signature,
      calibration_evidence_signature = evidence$integrity_signature,
      selected_candidate_id = selected, preparation_signature = search$preparation$preparation_signature),
    test_only = evidence$test_only, not_selected = FALSE,
    not_calibrated = evidence$test_only, calibration_status = evidence$calibration_status,
    formal_validation_status = "not_performed")
  payload$frozen_design_id <- paste0(if (evidence$test_only) "handoff-debug-" else "calibrated-design-",
    substr(.simulation_signature(payload), 1L, 16L))
  payload$bundle_signature <- .simulation_signature(payload)
  payload
}

# Purpose: independently recompute a producer artifact before validation can start.
# Input: evidence (or RDS path), explicit source checking. Output: readiness,
# recomputed winner and frozen whole-design bundle; malformed evidence stops.
adapt_calibration_evidence <- function(evidence, verify_sources = TRUE) {
  .handoff_flag(verify_sources, "verify_sources")
  if (is.character(evidence) && length(evidence) == 1L && !is.na(evidence)) evidence <- readRDS(evidence)
  required <- c("schema", "calibration_id", "mode", "status", "search_complete",
    "requested_execution_complete", "selected_candidate_id", "selection_provenance",
    "search_spec", "requested_trial_records", "candidate_assessments", "ranking", "selection",
    "source_fingerprints", "test_only", "calibration_status", "validation_status", "integrity_signature")
  if (!is.list(evidence) || !identical(names(evidence), required) ||
      !identical(evidence$schema, "tsah_calibration_evidence_v1") ||
      !identical(evidence$integrity_signature,
        .simulation_signature(evidence[setdiff(names(evidence), "integrity_signature")])))
    stop("Invalid or changed calibration evidence; asserted flags are insufficient.", call. = FALSE)
  .validate_production_calibration_search(evidence$search_spec, verify_sources = verify_sources)
  .validate_handoff_records(evidence$search_spec, evidence$requested_trial_records)
  expected <- .handoff_selection(evidence$search_spec, evidence$requested_trial_records,
                                 evidence$requested_execution_complete)
  checks <- list(calibration_id = evidence$search_spec$calibration_id,
    mode = evidence$search_spec$mode, status = expected$selection$status, search_complete = expected$complete,
    selected_candidate_id = expected$selection$selected_candidate_id,
    candidate_assessments = expected$assessment, ranking = expected$selection$ranking,
    selection = expected$selection, source_fingerprints = evidence$search_spec$source_fingerprints,
    test_only = expected$selection$test_only,
    calibration_status = expected$selection$calibration_status, validation_status = "not_performed",
    selection_provenance = list(producer = "make_calibration_evidence_v1",
      selection_rule = "H1_enrollment_then_minus_pi1_then_maxM_meanM_eta_thetaU_unrounded",
      search_signature = evidence$search_spec$search_signature,
      prespecified_budget = evidence$search_spec$budget))
  for (name in names(checks)) if (!identical(evidence[[name]], checks[[name]]))
    stop("Calibration evidence disagrees with independent recomputation: ", name, call. = FALSE)
  winner <- .freeze_calibration_evidence_winner(evidence)
  ready <- !evidence$test_only && evidence$search_complete && !is.null(winner) &&
    identical(evidence$mode, "formal_calibration") &&
    identical(evidence$calibration_status, "calibrated")
  list(ready = ready, status = if (ready) "ready_frozen_calibrated_rule" else if (evidence$test_only) {
      "not_ready_debug_only_calibration_source"
    } else if (!evidence$search_complete) "not_ready_incomplete_calibration" else "not_ready_no_selected_rule",
    selection = expected$selection, frozen_design = winner,
    evidence_signature = evidence$integrity_signature, test_only = evidence$test_only,
    mode = evidence$mode)
}

# Purpose: freeze only the adapter's recomputed winner, not a user-supplied ID.
# Input: complete evidence. Output: frozen design or NULL when no rule qualified.
freeze_calibration_winner <- function(evidence, verify_sources = TRUE) {
  adapt_calibration_evidence(evidence, verify_sources)$frozen_design
}
