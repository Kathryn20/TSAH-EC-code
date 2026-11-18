# Finite hybrid-calibration controller arithmetic, not an operating-characteristic
# certificate. Source: manuscript 3862145, Section 4.2 and Supplement S2.

.hybrid_scalar_probability <- function(x, name, open = FALSE) {
  if (!is.numeric(x) || is.complex(x) || length(x) != 1L || !is.finite(x) ||
      x < 0 || x > 1 || (open && (x == 0 || x == 1))) {
    stop(name, " must be one finite probability", if (open) " in (0,1)" else " in [0,1]",
         ".", call. = FALSE)
  }
  invisible(TRUE)
}

.hybrid_count <- function(x, name, positive = FALSE) {
  if (!is.numeric(x) || is.complex(x) || length(x) != 1L || !is.finite(x) ||
      x != floor(x) || x < as.integer(positive) || x > .Machine$integer.max) {
    stop(name, " must be one finite integer count.", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: conservative exact uncertainty for one scenario's requested trials.
# Input: positive r, unknown u, requested R and two-sided confidence level.
# Output: point probability only when u=0, unknown-outcome range, and CP L/U.
# L uses r successes; U uses r+u successes. Each endpoint is one-sided 97.5%
# at confidence=.95. These are program decisions, not comparative power.
cp_program_bounds <- function(r, u, R, confidence = .95) {
  .hybrid_count(R, "R", TRUE)
  .hybrid_count(r, "r")
  .hybrid_count(u, "u")
  .hybrid_scalar_probability(confidence, "confidence", TRUE)
  if (r + u > R) stop("Positive and unknown counts cannot exceed requested R.", call. = FALSE)
  tail <- (1 - confidence) / 2
  possible <- r + u
  list(R = R, r = r, u = u, known = R - u,
    point = if (u == 0) r / R else NA_real_,
    lower_probability = r / R, upper_probability = possible / R,
    L = if (r == 0) 0 else stats::qbeta(tail, r, R - r + 1),
    U = if (possible == R) 1 else stats::qbeta(1 - tail, possible + 1, R - possible),
    confidence = confidence)
}

.hybrid_candidate_metadata <- function(candidate_table) {
  needed <- c("candidate_id", "rule_id", "eta", "theta_U", "max_M", "mean_M")
  if (!is.data.frame(candidate_table) || !nrow(candidate_table) ||
      anyDuplicated(names(candidate_table)) || !all(needed %in% names(candidate_table))) {
    stop("Candidate table requires candidate_id, rule_id, eta, theta_U, max_M and mean_M.", call. = FALSE)
  }
  for (name in c("candidate_id", "rule_id")) {
    x <- candidate_table[[name]]
    if (!is.character(x) || anyNA(x) || any(!nzchar(x)) || anyDuplicated(x)) {
      stop("Candidate and rule IDs must be unique, explicit and nonempty.", call. = FALSE)
    }
  }
  for (name in c("eta", "theta_U", "max_M", "mean_M")) {
    x <- candidate_table[[name]]
    if (!is.numeric(x) || is.complex(x) || any(!is.finite(x))) {
      stop("Candidate ranking metadata must be finite numeric: ", name, call. = FALSE)
    }
  }
  if (any(candidate_table$eta < 0 | candidate_table$eta > 1 |
          candidate_table$theta_U < 0 | candidate_table$theta_U > 1 |
          candidate_table$max_M < 0 | candidate_table$max_M != floor(candidate_table$max_M) |
          candidate_table$mean_M < 0 | candidate_table$mean_M > candidate_table$max_M)) {
    stop("Invalid candidate thresholds or maximum/mean M.", call. = FALSE)
  }
  candidate_table[needed]
}

# Purpose: assess every evaluated mapping against the manuscript MC conditions.
# Inputs: ALL requested task rows (including failures/pending), candidate metadata,
# c0/c1 and confidence. Output: one candidate row with counts/bounds/enrollment.
# Reuses Batch 4 aggregation. Incomplete execution can be described but cannot
# produce an eligible winner; alpha_star remains a separately bound design input.
assess_hybrid_candidates <- function(records, candidate_table, c0 = .05, c1 = .80,
                                      confidence = .95, search_complete = TRUE) {
  metadata <- .hybrid_candidate_metadata(candidate_table)
  for (name in c("c0", "c1")) .hybrid_scalar_probability(get(name), name)
  .hybrid_scalar_probability(confidence, "confidence", TRUE)
  if (!is.logical(search_complete) || length(search_complete) != 1L || is.na(search_complete)) {
    stop("search_complete must be explicit TRUE/FALSE.", call. = FALSE)
  }
  needed <- c("candidate_id", "rule_id", "scenario_id", "replicate_id", "phase", "profile_id")
  if (!is.data.frame(records) || !nrow(records) || !all(needed %in% names(records)) ||
      !is.character(records$candidate_id) || anyNA(records$candidate_id) ||
      !setequal(unique(records$candidate_id), metadata$candidate_id) ||
      anyNA(records$scenario_id) || any(!records$scenario_id %in% c("H0", "H1"))) {
    stop("Supply all requested H0/H1 rows for exactly the evaluated candidates.", call. = FALSE)
  }
  if (!is.numeric(records$replicate_id) || is.complex(records$replicate_id) ||
      any(!is.finite(records$replicate_id)) || any(records$replicate_id < 1 |
      records$replicate_id != floor(records$replicate_id)) ||
      anyDuplicated(paste(records$candidate_id, records$scenario_id, records$replicate_id, sep = "\r"))) {
    stop("Each candidate/scenario/replicate must appear once.", call. = FALSE)
  }
  index <- match(records$candidate_id, metadata$candidate_id)
  if (anyNA(records$rule_id) || any(records$rule_id != metadata$rule_id[index])) {
    stop("Candidate records do not match the frozen rule IDs.", call. = FALSE)
  }
  if (length(unique(records$phase)) != 1L) stop("Do not pool different search phases.", call. = FALSE)
  if (!exists("summarize_trial_records", mode = "function")) {
    stop("Load simulation_summary.R before hybrid assessment.", call. = FALSE)
  }
  summaries <- summarize_trial_records(records,
    group_by = c("candidate_id", "rule_id", "phase", "scenario_id", "profile_id"))$groups
  if (nrow(summaries) != 2L * nrow(metadata)) {
    stop("Each evaluated candidate requires exactly one H0 and one H1 profile summary.", call. = FALSE)
  }
  for (id in metadata$candidate_id) {
    g <- summaries[summaries$candidate_id == id, , drop = FALSE]
    if (!setequal(g$scenario_id, c("H0", "H1")) ||
        length(unique(g$profile_id)) != 1L) {
      stop("Missing scenario or mixed budget profiles for candidate: ", id, call. = FALSE)
    }
  }
  complete <- isTRUE(search_complete) && all(records$status == "completed")
  rows <- lapply(seq_len(nrow(metadata)), function(i) {
    id <- metadata$candidate_id[i]
    g <- summaries[summaries$candidate_id == id, , drop = FALSE]
    h0 <- g[g$scenario_id == "H0", , drop = FALSE]
    h1 <- g[g$scenario_id == "H1", , drop = FALSE]
    b0 <- cp_program_bounds(h0$positive_count, h0$decisions_unknown, h0$R_requested, confidence)
    b1 <- cp_program_bounds(h1$positive_count, h1$decisions_unknown, h1$R_requested, confidence)
    execution_complete <- all(g$R_completed == g$R_requested)
    evaluable <- h1$enrollment_unknown == 0L && is.finite(h1$expected_total_enrollment)
    meets0 <- b0$U <= c0
    meets1 <- b1$L >= c1
    cbind(metadata[i, , drop = FALSE], data.frame(
      R0 = b0$R, r0 = b0$r, u0 = b0$u, L0 = b0$L, U0 = b0$U,
      pi0_point = b0$point, pi0_lower = b0$lower_probability, pi0_upper = b0$upper_probability,
      R1 = b1$R, r1 = b1$r, u1 = b1$u, L1 = b1$L, U1 = b1$U,
      pi1_point = b1$point, pi1_lower = b1$lower_probability, pi1_upper = b1$upper_probability,
      pi1_rank = b1$lower_probability,
      expected_enrollment_h1 = h1$expected_total_enrollment,
      expected_enrollment_mcse_h1 = h1$expected_total_enrollment_mcse,
      enrollment_known_h1 = h1$enrollment_known, enrollment_unknown_h1 = h1$enrollment_unknown,
      enrollment_evaluable_h1 = evaluable,
      c0 = c0, c1 = c1, confidence = confidence,
      meets_null_MC = meets0, meets_alt_MC = meets1, meets_MC = meets0 && meets1,
      execution_complete = execution_complete, search_complete = complete,
      eligible_for_ranking = meets0 && meets1 && evaluable && execution_complete && complete,
      test_only = TRUE, not_calibrated = TRUE,
      calibration_status = "not_calibrated", validation_status = "not_performed",
      assessment_status = if (!complete) "partial_debug_assessment" else if (meets0 && meets1 && evaluable) {
        "debug_conditions_met"
      } else "debug_conditions_not_met", stringsAsFactors = FALSE), row.names = NULL)
  })
  result <- do.call(rbind, rows)
  rownames(result) <- NULL
  attr(result, "scenario_summaries") <- summaries
  result
}

# Purpose: apply the prespecified unrounded ranking, without approving a trial.
# Input: assessed candidate table and explicit completed-search state.
# Output: debug selected ID/summary or an empty selection with its reason.
# Supplement S2 ordering: H1 enrollment, conservative pi1+, maxM, meanM, eta,
# theta_U. Frozen-map integrity and independent validation remain separate.
select_hybrid_rule <- function(assessments, search_complete = TRUE,
                                mode = "calibration_debug") {
  if (!identical(mode, "calibration_debug")) {
    stop("This entry supports calibration_debug only; no formal calibration is authorized here.", call. = FALSE)
  }
  if (!is.logical(search_complete) || length(search_complete) != 1L || is.na(search_complete)) {
    stop("search_complete must be explicit TRUE/FALSE.", call. = FALSE)
  }
  .hybrid_candidate_metadata(assessments)
  needed <- c("R0", "r0", "u0", "R1", "r1", "u1", "L0", "U0", "L1", "U1",
    "pi1_rank", "expected_enrollment_h1", "expected_enrollment_mcse_h1",
    "enrollment_known_h1", "enrollment_unknown_h1", "enrollment_evaluable_h1",
    "c0", "c1", "confidence", "meets_null_MC", "meets_alt_MC", "meets_MC",
    "execution_complete", "search_complete", "eligible_for_ranking")
  if (!all(needed %in% names(assessments))) stop("Supply the complete assessed candidate table.", call. = FALSE)
  flag_fields <- c("enrollment_evaluable_h1", "meets_null_MC", "meets_alt_MC", "meets_MC",
                   "execution_complete", "search_complete", "eligible_for_ranking")
  if (any(vapply(assessments[flag_fields], function(x) !is.logical(x) || anyNA(x), logical(1)))) {
    stop("Assessment status flags must be explicit logical values.", call. = FALSE)
  }
  for (i in seq_len(nrow(assessments))) {
    a <- assessments[i, , drop = FALSE]
    for (name in c("c0", "c1")) .hybrid_scalar_probability(a[[name]], name)
    b0 <- cp_program_bounds(a$r0, a$u0, a$R0, a$confidence)
    b1 <- cp_program_bounds(a$r1, a$u1, a$R1, a$confidence)
    for (name in c("enrollment_known_h1", "enrollment_unknown_h1")) .hybrid_count(a[[name]], name)
    if (a$enrollment_known_h1 + a$enrollment_unknown_h1 != a$R1 ||
        !is.numeric(a$expected_enrollment_h1) || is.complex(a$expected_enrollment_h1) ||
        (!is.na(a$expected_enrollment_h1) && (!is.finite(a$expected_enrollment_h1) || a$expected_enrollment_h1 < 0))) {
      stop("Invalid H1 enrollment accounting.", call. = FALSE)
    }
    evaluable <- a$enrollment_unknown_h1 == 0L && is.finite(a$expected_enrollment_h1)
    expected <- c(b0$L, b0$U, b1$L, b1$U, b1$lower_probability)
    actual <- unlist(a[c("L0", "U0", "L1", "U1", "pi1_rank")], use.names = FALSE)
    if (!isTRUE(all.equal(actual, expected, tolerance = 0)) ||
        a$meets_null_MC != (b0$U <= a$c0) || a$meets_alt_MC != (b1$L >= a$c1) ||
        a$meets_MC != (a$meets_null_MC && a$meets_alt_MC) ||
        a$enrollment_evaluable_h1 != evaluable ||
        a$eligible_for_ranking != (a$meets_MC && evaluable && a$execution_complete && a$search_complete)) {
      stop("Assessment counts, CP bounds or eligibility were changed inconsistently.", call. = FALSE)
    }
  }
  # Candidates must have been assessed under one condition/confidence profile.
  if (any(vapply(assessments[c("c0", "c1", "confidence")], function(x) length(unique(x)) != 1L,
                 logical(1)))) stop("Do not rank mixed MC condition profiles.", call. = FALSE)
  complete <- isTRUE(search_complete) && all(assessments$search_complete) &&
              all(assessments$execution_complete)
  eligible <- if (complete) assessments$eligible_for_ranking else rep(FALSE, nrow(assessments))
  ranking <- assessments[eligible, , drop = FALSE]
  if (nrow(ranking)) {
    ranking <- ranking[order(ranking$expected_enrollment_h1, -ranking$pi1_rank,
      ranking$max_M, ranking$mean_M, ranking$eta, ranking$theta_U), , drop = FALSE]
  }
  rownames(ranking) <- NULL
  ranking$selection_rank <- seq_len(nrow(ranking))
  selected <- if (nrow(ranking)) ranking[1L, , drop = FALSE] else NULL
  list(status = if (!complete) "incomplete_debug_search" else if (is.null(selected)) {
      "no_candidate_met_debug_MC_criterion"
    } else "debug_rule_selected",
    selected_candidate_id = if (is.null(selected)) NULL else selected$candidate_id,
    selected_summary = selected, ranking = ranking,
    search_complete = complete, mode = mode, test_only = TRUE, not_calibrated = TRUE,
    calibration_status = "not_calibrated", validation_status = "not_performed",
    interpretation = if (!complete) {
      "Incomplete execution; no winner is reported. Unknown decisions remain in conservative diagnostics."
    } else if (is.null(selected)) {
      "No rule selected under the debug budget; this is not a rejection of the design under formal budgets."
    } else {
      "Debug-only ranking result; no formally calibrated or independently validated design is established."
    })
}
