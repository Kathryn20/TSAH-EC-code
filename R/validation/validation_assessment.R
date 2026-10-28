# Fixed-rule validation arithmetic and DEBUG reporting only.
# Source: manuscript 3862145, Section 4.2 and Supplement S2. No candidate search,
# rule selection, data generation, or formal-validation certification occurs here.

.validation_execution_flag <- function(x) {
  if (!is.logical(x) || length(x) != 1L || is.na(x)) {
    stop("execution_complete must be explicit TRUE/FALSE.", call. = FALSE)
  }
  invisible(TRUE)
}

.validation_count_projection <- function(x, name, confidence) {
  if (!is.list(x) || is.data.frame(x) || is.null(names(x)) ||
      anyDuplicated(names(x)) || !all(c("r", "u", "R") %in% names(x))) {
    stop(name, " must supply explicit r, u and R counts.", call. = FALSE)
  }
  cp_program_bounds(r = x$r, u = x$u, R = x$R, confidence = confidence)
}

# Purpose: apply the manuscript's pass/fail/inconclusive comparisons to counts.
# Input: H0/H1 positive/unknown/requested counts, prespecified targets/confidence
# and execution-complete flag. Output: arithmetic classification and conservative
# CP endpoints. A result here never authorizes or certifies formal validation.
classify_validation_counts <- function(null, alternative, execution_complete = TRUE,
                                        c0 = .05, c1 = .80, confidence = .95) {
  .validation_execution_flag(execution_complete)
  .hybrid_scalar_probability(c0, "c0")
  .hybrid_scalar_probability(c1, "c1")
  .hybrid_scalar_probability(confidence, "confidence", TRUE)
  if (!exists("cp_program_bounds", mode = "function")) {
    stop("Load the pure CP arithmetic module before validation assessment.", call. = FALSE)
  }
  b0 <- .validation_count_projection(null, "null", confidence)
  b1 <- .validation_count_projection(alternative, "alternative", confidence)
  pass <- b0$U <= c0 && b1$L >= c1
  fail <- b0$L > c0 || b1$U < c1
  if (pass && fail) stop("Inconsistent CP bounds produced overlapping classifications.", call. = FALSE)
  arithmetic <- if (pass) "passing" else if (fail) "failing" else "inconclusive"
  rows <- lapply(list(H0 = b0, H1 = b1), function(b) data.frame(
    R_requested = b$R, positive = b$r, unknown = b$u, known = b$known,
    point_probability = b$point, lower_probability = b$lower_probability,
    upper_probability = b$upper_probability, L = b$L, U = b$U))
  bounds <- do.call(rbind, rows)
  bounds$scenario_id <- c("H0", "H1")
  bounds <- bounds[c("scenario_id", setdiff(names(bounds), "scenario_id"))]
  rownames(bounds) <- NULL
  list(classification = if (execution_complete) arithmetic else "incomplete_execution",
    diagnostic_statistical_classification = arithmetic,
    execution_complete = execution_complete, CP_bounds = bounds,
    counts = list(H0 = list(r = b0$r, u = b0$u, R = b0$R),
                  H1 = list(r = b1$r, u = b1$u, R = b1$R)),
    c0 = c0, c1 = c1, confidence = confidence,
    comparison = list(passing = pass, failing = fail,
      null_upper_within_target = b0$U <= c0, alt_lower_within_target = b1$L >= c1,
      null_lower_exceeds_target = b0$L > c0, alt_upper_below_target = b1$U < c1),
    formal_validation_status = "not_validated", authority = "count_arithmetic_only")
}

# Purpose: summarize ALL requested rows for one frozen rule and classify DEBUG.
# Input: validation_debug task records, completed-execution flag, targets and
# optional planned per-scenario R. Output: reused summaries, CP endpoints and
# debug_classification; formal_validation_status ALWAYS remains not_validated.
# Early stops have known phi_pos and not-run phi2=NA. Engineering errors/pending
# tasks force incomplete_execution even if their diagnostic CP comparisons pass.
classify_validation_records <- function(records, execution_complete = TRUE,
    mode = "validation_debug", c0 = .05, c1 = .80, confidence = .95, expected_R = NULL) {
  .validation_execution_flag(execution_complete)
  if (!identical(mode, "validation_debug")) {
    stop("This task-record entry supports validation_debug only; formal validation is not authorized.", call. = FALSE)
  }
  needed <- c("task_id", "phase", "scenario_id", "profile_id", "replicate_id",
              "frozen_design_id", "validation_id", "rule_id", "status")
  if (!is.data.frame(records) || !nrow(records) || anyDuplicated(names(records)) ||
      !all(needed %in% names(records))) {
    stop("Supply all requested validation tasks with frozen-design and run identities.", call. = FALSE)
  }
  identity <- c("frozen_design_id", "validation_id", "rule_id", "profile_id", "phase")
  for (name in identity) {
    values <- records[[name]]
    if (!is.character(values) || anyNA(values) || any(!nzchar(trimws(values))) ||
        length(unique(values)) != 1L) {
      stop("One explicit, consistent identity is required: ", name, call. = FALSE)
    }
  }
  if (!identical(unique(records$phase), "validation_debug") ||
      !is.character(records$scenario_id) || anyNA(records$scenario_id) ||
      !setequal(unique(records$scenario_id), c("H0", "H1"))) {
    stop("Validation debug requires exactly H0 and H1 in its dedicated phase.", call. = FALSE)
  }
  reps <- records$replicate_id
  if (!is.numeric(reps) || is.complex(reps) || any(!is.finite(reps)) ||
      any(reps < 1 | reps != floor(reps)) ||
      anyDuplicated(paste(records$scenario_id, reps, sep = "::"))) {
    stop("Each scenario/replicate must appear exactly once.", call. = FALSE)
  }
  counts <- table(factor(records$scenario_id, levels = c("H0", "H1")))
  if (length(unique(as.integer(counts))) != 1L ||
      any(vapply(c("H0", "H1"), function(s) {
        !identical(as.numeric(sort(reps[records$scenario_id == s])),
                   as.numeric(seq_len(counts[[s]])))
      }, logical(1)))) {
    stop("Both scenarios must retain the complete, matching requested replicate sequence.", call. = FALSE)
  }
  if (!is.null(expected_R)) {
    .hybrid_count(expected_R, "expected_R", TRUE)
    if (any(counts != expected_R)) stop("Task rows do not match the predeclared per-scenario R.", call. = FALSE)
  }
  if ("test_only" %in% names(records) &&
      (!is.logical(records$test_only) || anyNA(records$test_only) || any(!records$test_only))) {
    stop("validation_debug task rows cannot be relabelled non-test-only.", call. = FALSE)
  }
  if (!exists("summarize_trial_records", mode = "function")) {
    stop("Load the existing task summary module before validation assessment.", call. = FALSE)
  }
  tables <- summarize_trial_records(records, group_by =
    c("validation_id", "frozen_design_id", "rule_id", "phase", "scenario_id", "profile_id"))
  groups <- tables$groups
  if (nrow(groups) != 2L) stop("Exactly two fixed-rule scenario summaries are required.", call. = FALSE)
  groups <- groups[match(c("H0", "H1"), groups$scenario_id), , drop = FALSE]
  rownames(groups) <- NULL
  complete <- isTRUE(execution_complete) && all(records$status == "completed")
  assessment <- classify_validation_counts(
    null = list(r = groups$positive_count[1L], u = groups$decisions_unknown[1L], R = groups$R_requested[1L]),
    alternative = list(r = groups$positive_count[2L], u = groups$decisions_unknown[2L], R = groups$R_requested[2L]),
    execution_complete = complete, c0 = c0, c1 = c1, confidence = confidence)
  list(debug_classification = assessment$classification,
    diagnostic_statistical_classification = assessment$diagnostic_statistical_classification,
    formal_validation_status = "not_validated", validation_status = "not_performed",
    calibration_status = "not_calibrated", test_only = TRUE, mode = mode,
    frozen_design_id = unique(records$frozen_design_id),
    validation_id = unique(records$validation_id), rule_id = unique(records$rule_id),
    execution_complete = complete, CP_bounds = assessment$CP_bounds,
    counts = assessment$counts, c0 = c0, c1 = c1, confidence = confidence,
    requested_trials = nrow(records), completed_trials = sum(records$status == "completed"),
    failed_trials = sum(records$status == "failed"),
    pending_trials = sum(!records$status %in% c("completed", "failed")),
    scenario_summaries = groups, summary_tables = tables,
    interpretation = if (!complete) {
      "Incomplete execution; conservative diagnostics retained, no complete validation conclusion."
    } else {
      "Workflow-debug classification only; the fixture is neither a calibration winner nor formally validated."
    })
}
