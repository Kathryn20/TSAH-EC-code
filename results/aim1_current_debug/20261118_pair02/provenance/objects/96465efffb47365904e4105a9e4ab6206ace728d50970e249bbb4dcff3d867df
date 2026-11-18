# Shared task summaries; these functions neither select nor certify rules.
# Source: manuscript 3862145, Section 7.3 and Supplement S2/S3; every requested
# complete trial contributes once, including Stage 1 stops and M=0 paths.

# Purpose: reject malformed records before any missing-value aggregation.
# Input/output: one row per requested task; adds typed unavailable metric columns.
.validate_summary_records <- function(records, group_by) {
  required <- c("task_id", "status", group_by)
  if (!is.data.frame(records) || !nrow(records) || anyDuplicated(names(records)) ||
      !all(required %in% names(records))) {
    stop("Summary requires a nonempty data.frame with unique columns, task IDs, status and grouping fields.", call. = FALSE)
  }
  if (!is.character(records$task_id) || anyNA(records$task_id) ||
      any(!nzchar(records$task_id)) || anyDuplicated(records$task_id)) {
    stop("Each requested task must have one unique nonempty task_id.", call. = FALSE)
  }
  allowed <- c("completed", "failed", "not_started", "pending", "running")
  if (!is.character(records$status) || anyNA(records$status) ||
      any(!records$status %in% allowed)) stop("Invalid task status.", call. = FALSE)
  for (name in group_by) {
    if ((!is.character(records[[name]]) && !is.numeric(records[[name]])) ||
        anyNA(records[[name]]) || any(!nzchar(as.character(records[[name]])))) {
      stop("Grouping fields must be explicit and nonmissing: ", name, call. = FALSE)
    }
  }
  formal <- records$phase %in% c("calibration", "validation")
  if (!"test_only" %in% names(records)) {
    if (any(formal)) stop("Formal-phase records require explicit test_only=FALSE.", call. = FALSE)
    records$test_only <- TRUE
  }
  if (!is.logical(records$test_only) || anyNA(records$test_only) ||
      any(records$test_only == formal)) {
    stop("Task phase and test_only qualification disagree.", call. = FALSE)
  }
  numeric_fields <- c("phi_pos", "phi2", "stage1_positive", "stage2_positive",
    "n_s", "n_e", "n_cc", "n_new", "n_cc_plan", "n_cc_final", "n_locked_ec",
    "M", "ess_plan", "ess_op", "ess_final", "estimate", "se", "ci_lower",
    "ci_upper", "ci_level", "true_ate")
  logical_fields <- c("stage2_started", "ec_eligible", "ci_available")
  character_fields <- c("path", "analysis_status", "fallback_reason")
  for (name in setdiff(numeric_fields, names(records))) records[[name]] <- NA_real_
  for (name in setdiff(logical_fields, names(records))) records[[name]] <- NA
  for (name in setdiff(character_fields, names(records))) records[[name]] <- NA_character_
  binary <- c("phi_pos", "phi2", "stage1_positive", "stage2_positive", logical_fields)
  for (name in binary) {
    x <- records[[name]]
    if ((!is.numeric(x) && !is.logical(x)) || is.complex(x) ||
        any(!is.na(x) & (!is.finite(x) | !x %in% c(0, 1)))) {
      stop("Invalid binary field: ", name, call. = FALSE)
    }
  }
  for (name in numeric_fields) {
    x <- records[[name]]
    if ((!is.numeric(x) && !(is.logical(x) && all(is.na(x)))) || is.complex(x)) {
      stop("Invalid numeric field: ", name, call. = FALSE)
    }
  }
  if (any(!is.na(records$ci_level) & (!is.finite(records$ci_level) |
      records$ci_level <= 0 | records$ci_level >= 1))) {
    stop("CI level must lie in (0,1) or remain explicitly unknown.", call. = FALSE)
  }
  counts <- c("n_s", "n_e", "n_cc", "n_new", "n_cc_plan", "n_cc_final", "n_locked_ec", "M")
  for (name in counts) {
    x <- records[[name]]
    if (any(!is.na(x) & (!is.finite(x) | x < 0 | x != floor(x)))) {
      stop("Invalid nonnegative count: ", name, call. = FALSE)
    }
  }
  for (name in c("ess_plan", "ess_op", "ess_final")) {
    x <- records[[name]]
    if (any(!is.na(x) & (!is.finite(x) | x < 0))) {
      stop("ESS must be nonnegative and finite or explicitly unavailable: ", name, call. = FALSE)
    }
  }
  for (name in character_fields) {
    if (!is.character(records[[name]]) &&
        !(is.logical(records[[name]]) && all(is.na(records[[name]])))) {
      stop("Invalid categorical field: ", name, call. = FALSE)
    }
  }
  done <- records$status == "completed"
  needed <- c("path", "stage2_started", "phi_pos", "stage1_positive",
              "stage2_positive", "n_new", "true_ate", "ci_available")
  if (any(vapply(records[needed], function(x) any(is.na(x[done])), logical(1)))) {
    stop("Completed records need an explicit path, decision, enrollment and scenario truth.", call. = FALSE)
  }
  paths <- c("stage1_futility", "stage1_early_positive", "continuation_M0", "stage2_completed")
  if (any(done & !records$path %in% paths)) stop("Unknown completed-trial path.", call. = FALSE)
  s2 <- records$stage2_started %in% TRUE
  if (any(done & ((records$path == "stage2_completed") != s2))) {
    stop("Completed path and Stage 2 membership disagree.", call. = FALSE)
  }
  if (any(done & s2 & is.na(records$phi2)) ||
      any(done & !s2 & !is.na(records$phi2))) {
    stop("phi2 is known only for executed completed Stage 2 trials.", call. = FALSE)
  }
  if (any(done & records$phi_pos != records$stage1_positive + records$stage2_positive) ||
      any(done & records$stage1_positive != as.integer(records$path == "stage1_early_positive")) ||
      any(done & !s2 & records$stage2_positive != 0) ||
      any(done & s2 & records$stage2_positive != records$phi2)) {
    stop("Mutually exclusive program-decision contributions disagree.", call. = FALSE)
  }
  if (any(done & !is.finite(records$true_ate))) stop("Scenario truth must be finite.", call. = FALSE)
  ci <- records$ci_available %in% TRUE
  if (any(ci & (!s2 | !is.finite(records$ci_lower) | !is.finite(records$ci_upper) |
                records$ci_lower > records$ci_upper | !is.finite(records$true_ate)))) {
    stop("Available intervals require Stage 2, finite ordered endpoints and truth.", call. = FALSE)
  }
  records
}

.summary_mean <- function(x) {
  x <- x[is.finite(x)]
  if (length(x)) mean(x) else NA_real_
}

# Purpose: count categories while retaining missingness rather than silently
# deleting failures. Input: one group and category column. Output: long counts.
.summary_category_counts <- function(g, field, group_values) {
  values <- as.character(g[[field]])
  values[is.na(values) | !nzchar(values)] <- "unavailable"
  tab <- table(values)
  cbind(group_values[rep(1L, length(tab)), , drop = FALSE],
    data.frame(category = names(tab), n = as.integer(tab),
               denominator_requested = nrow(g), stringsAsFactors = FALSE),
    row.names = NULL)
}

# Purpose: summarize requested tasks with honest denominators and phase labels.
# Input: one row per requested task, including failed/pending tasks. Required:
# task_id/status and phase/scenario_id/profile_id; rule_id groups when supplied.
# Output: grouped decisions/enrollment/inference, path/status/fallback counts,
# and ESS availability. Different profiles are never pooled by default.
# This is not admissibility assessment or independent validation.
summarize_trial_records <- function(records,
    group_by = intersect(c("phase", "scenario_id", "profile_id", "rule_id"), names(records))) {
  if (!is.character(group_by) || !length(group_by) || anyDuplicated(group_by) ||
      !all(c("phase", "scenario_id", "profile_id") %in% group_by)) {
    stop("Summary must group phase, scenario_id and profile_id separately.", call. = FALSE)
  }
  records <- .validate_summary_records(records, group_by)
  # Interaction of integer matches avoids collisions from separators in IDs.
  group_factors <- lapply(records[group_by], function(x) factor(x, levels = unique(x)))
  keys <- do.call(interaction, c(group_factors, list(drop = TRUE, lex.order = TRUE)))
  indices <- split(seq_len(nrow(records)), keys)
  out <- lapply(indices, function(idx) {
    g <- records[idx, , drop = FALSE]
    identity <- g[1L, group_by, drop = FALSE]
    R <- nrow(g)
    done <- g$status == "completed"
    known <- !is.na(g$phi_pos)
    r <- sum(g$phi_pos[known] == 1)
    u <- sum(!known)
    early <- sum(g$stage1_positive == 1, na.rm = TRUE)
    comparative <- sum(g$stage2_positive == 1, na.rm = TRUE)
    p <- if (!u) r / R else NA_real_
    enrolled <- is.finite(g$n_new)
    s2 <- g$stage2_started %in% TRUE
    ns2 <- sum(s2)
    entry_unknown <- sum(is.na(g$stage2_started))
    s2_known <- s2 & !is.na(g$phi2)
    r2 <- sum(g$phi2[s2_known] == 1)
    u2 <- ns2 - sum(s2_known)
    denominator_complete <- entry_unknown == 0L
    s2_prob <- if (ns2 && !u2 && denominator_complete) r2 / ns2 else NA_real_
    possible_s2 <- ns2 + entry_unknown
    est <- s2 & is.finite(g$estimate) & is.finite(g$true_ate)
    ci <- s2 & g$ci_available %in% TRUE
    ci_levels <- g$ci_level[ci]
    known_ci_levels <- unique(ci_levels[!is.na(ci_levels)])
    if (length(known_ci_levels) > 1L ||
        (length(known_ci_levels) == 1L && anyNA(ci_levels))) {
      stop("Do not pool different or known/unknown CI levels within a summary group.", call. = FALSE)
    }
    bias <- g$estimate[est] - g$true_ate[est]
    covered <- g$ci_lower[ci] <= g$true_ate[ci] & g$ci_upper[ci] >= g$true_ate[ci]
    topup_ok <- s2 & is.finite(g$n_cc_plan) & is.finite(g$n_cc_final)
    topup <- g$n_cc_final[topup_ok] - g$n_cc_plan[topup_ok]
    if (any(topup < 0)) stop("CC final target cannot decrease its initial commitment.", call. = FALSE)
    membership_known <- sum(s2 & !is.na(g$ec_eligible))
    test_only <- all(g$test_only)
    formal_validation <- !test_only && identical(as.character(identity$phase), "validation")
    row <- data.frame(
      R_requested = R, R_completed = sum(done), R_failed = sum(g$status == "failed"),
      R_not_started = sum(!g$status %in% c("completed", "failed")),
      decisions_known = sum(known), decisions_unknown = u,
      positive_count = r, stage1_positive_count = early, stage2_positive_count = comparative,
      positive_probability = p, positive_lower = r / R, positive_upper = (r + u) / R,
      positive_mcse = if (is.finite(p)) sqrt(p * (1 - p) / R) else NA_real_,
      stage1_positive_probability = if (all(!is.na(g$stage1_positive))) early / R else NA_real_,
      stage2_positive_probability = if (all(!is.na(g$stage2_positive))) comparative / R else NA_real_,
      enrollment_known = sum(enrolled), enrollment_unknown = sum(!enrolled),
      expected_total_enrollment = if (all(enrolled)) mean(g$n_new) else NA_real_,
      expected_total_enrollment_mcse = if (all(enrolled) && R >= 2L) stats::sd(g$n_new) / sqrt(R) else NA_real_,
      completed_enrollment_n = sum(done & enrolled),
      completed_enrollment_mean_diagnostic = .summary_mean(g$n_new[done & enrolled]),
      n_s_mean = if (all(is.finite(g$n_s))) mean(g$n_s) else NA_real_,
      n_e_mean = if (all(is.finite(g$n_e))) mean(g$n_e) else NA_real_,
      n_cc_mean = if (all(is.finite(g$n_cc))) mean(g$n_cc) else NA_real_,
      R_stage2_entered = ns2, R_stage2_entry_unknown = entry_unknown,
      stage2_denominator_complete = denominator_complete,
      stage2_decisions_known = sum(s2_known), stage2_decisions_unknown = u2,
      stage2_rejections = r2, stage2_rejection_probability = s2_prob,
      stage2_rejection_lower = if (possible_s2) r2 / possible_s2 else NA_real_,
      stage2_rejection_upper = if (possible_s2) (r2 + u2 + entry_unknown) / possible_s2 else NA_real_,
      stage2_enrollment_n = sum(s2 & enrolled),
      stage2_enrollment_mean_diagnostic = .summary_mean(g$n_new[s2 & enrolled]),
      N_est = sum(est), estimate_availability_among_known_stage2 = if (ns2) sum(est) / ns2 else NA_real_,
      estimate_mean = .summary_mean(g$estimate[est]),
      bias = if (length(bias)) mean(bias) else NA_real_,
      rmse = if (length(bias)) sqrt(mean(bias^2)) else NA_real_,
      N_se = sum(s2 & is.finite(g$se)), se_mean = .summary_mean(g$se[s2]),
      N_CI = sum(ci), ci_availability_among_known_stage2 = if (ns2) sum(ci) / ns2 else NA_real_,
      ci_level = if (length(known_ci_levels)) known_ci_levels else NA_real_,
      coverage_given_available_CI = if (length(covered)) mean(covered) else NA_real_,
      ci_width_mean = .summary_mean(g$ci_upper[ci] - g$ci_lower[ci]),
      cc_plan_n = sum(s2 & is.finite(g$n_cc_plan)), cc_plan_mean = .summary_mean(g$n_cc_plan[s2]),
      cc_final_n = sum(s2 & is.finite(g$n_cc_final)), cc_final_mean = .summary_mean(g$n_cc_final[s2]),
      cc_topup_n = length(topup), cc_topup_trigger_count = sum(topup > 0),
      cc_topup_mean = .summary_mean(topup),
      locked_ec_n = sum(s2 & is.finite(g$n_locked_ec)), locked_ec_mean = .summary_mean(g$n_locked_ec[s2]),
      ec_eligibility_known = membership_known,
      ec_eligible_count = sum(s2 & g$ec_eligible %in% TRUE),
      test_only = test_only,
      calibration_status = if (formal_validation) "calibrated" else "not_calibrated",
      validation_status = if (formal_validation && any(g$status %in% c("completed", "failed"))) {
        "pending_assessment"
      } else "not_performed",
      stringsAsFactors = FALSE)
    row$positive_probability_label <- if (identical(as.character(identity$scenario_id), "H0")) {
      "pi0_plus_reference_null"
    } else if (identical(as.character(identity$scenario_id), "H1")) {
      "pi1_plus_reference_alternative"
    } else "positive_program_decision_probability"
    row$interpretation <- if (test_only) {
      "Finite implementation/runtime pilot; no design selection, calibration or independent validation."
    } else {
      "Descriptive formal-task summary; qualification and classification belong to the original evidence and assessment controller."
    }
    ess <- lapply(c("ess_plan", "ess_op", "ess_final"), function(field) {
      measured <- s2 & is.finite(g[[field]])
      cbind(identity, data.frame(metric = field, denominator_known_stage2 = ns2,
        stage2_entry_unknown = entry_unknown, n_available = sum(measured),
        n_unavailable_among_known_stage2 = ns2 - sum(measured),
        n_actual_zero = sum(g[[field]][measured] == 0),
        availability_among_known_stage2 = if (ns2) sum(measured) / ns2 else NA_real_,
        mean_given_available = .summary_mean(g[[field]][measured]), stringsAsFactors = FALSE))
    })
    list(groups = cbind(identity, row, row.names = NULL),
      paths = .summary_category_counts(g, "path", identity),
      statuses = .summary_category_counts(g, "status", identity),
      analysis_statuses = .summary_category_counts(g, "analysis_status", identity),
      fallbacks = .summary_category_counts(g, "fallback_reason", identity),
      ess = do.call(rbind, ess))
  })
  result <- lapply(names(out[[1L]]), function(name) {
    x <- do.call(rbind, lapply(out, `[[`, name)); rownames(x) <- NULL; x
  })
  names(result) <- names(out[[1L]])
  result
}
