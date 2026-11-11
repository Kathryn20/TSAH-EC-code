# Table 8 reporting from saved trial records (manuscript 3862145, Section 7.3).
# Source simulation_summary.R first. This module only reads results and writes tables.

.table8_validation_classification <- function(records, groups, classification) {
  if (!is.logical(records$test_only) || anyNA(records$test_only)) {
    stop("Each record must declare its test_only status.", call. = FALSE)
  }
  if (all(records$test_only) && !any(records$phase == "validation")) {
    if (!is.null(classification)) {
      stop("Test-only records cannot be paired with a formal validation classification.",
           call. = FALSE)
    }
    return("not_performed")
  }

  ids <- c("validation_id", "frozen_design_id", "calibration_id",
           "evidence_signature", "validation_plan_signature")
  allowed <- c("passing", "failing", "inconclusive", "incomplete_execution")
  if (any(records$test_only) || !all(records$phase == "validation") ||
      !is.list(classification) || !identical(classification$mode, "formal_validation") ||
      !identical(classification$test_only, FALSE) ||
      !identical(classification$classification, classification$formal_validation_status) ||
      length(classification$classification) != 1L ||
      !classification$classification %in% allowed ||
      !all(ids %in% names(records))) {
    stop("Formal records require the matching formal validation classification.", call. = FALSE)
  }
  for (id in ids) {
    value <- classification[[id]]
    if (!is.character(value) || length(value) != 1L || is.na(value) ||
        !nzchar(value) || !identical(unique(records[[id]]), value)) {
      stop("Validation classification and records disagree on ", id, ".", call. = FALSE)
    }
  }
  for (i in seq_len(nrow(groups))) {
    counts <- classification$counts[[groups$scenario_id[i]]]
    expected <- c(r = groups$positive_count[i], u = groups$decisions_unknown[i],
                  R = groups$R_requested[i])
    actual <- unlist(counts[names(expected)], use.names = FALSE)
    if (!is.numeric(actual) || !identical(as.numeric(actual), as.numeric(expected))) {
      stop("Validation classification and records have different decision counts.",
           call. = FALSE)
    }
  }
  if (classification$classification != "incomplete_execution" &&
      (!identical(classification$execution_complete, TRUE) || any(records$status != "completed"))) {
    stop("A completed validation classification requires completed tasks.", call. = FALSE)
  }
  if (!is.logical(classification$execution_complete) ||
      length(classification$execution_complete) != 1L || is.na(classification$execution_complete)) {
    stop("Validation classification requires an explicit execution-complete flag.", call. = FALSE)
  }
  # Independent report check: two-sided 95% CP endpoints are the manuscript's
  # one-sided 97.5% bounds. Unknown decisions enter only the upper endpoint.
  lower <- vapply(seq_len(nrow(groups)), function(i) {
    stats::binom.test(groups$positive_count[i], groups$R_requested[i], conf.level = .95)$conf.int[1L]
  }, numeric(1))
  upper <- vapply(seq_len(nrow(groups)), function(i) {
    stats::binom.test(groups$positive_count[i] + groups$decisions_unknown[i],
      groups$R_requested[i], conf.level = .95)$conf.int[2L]
  }, numeric(1))
  h0 <- match("H0", groups$scenario_id); h1 <- match("H1", groups$scenario_id)
  expected <- if (!classification$execution_complete || any(records$status != "completed")) {
    "incomplete_execution"
  } else if (upper[h0] <= .05 && lower[h1] >= .80) "passing" else if (
    lower[h0] > .05 || upper[h1] < .80) "failing" else "inconclusive"
  if (!identical(classification$classification, expected)) {
    stop("Validation classification is inconsistent with recomputed CP bounds and execution status.",
      call. = FALSE)
  }
  classification$classification
}

# Input: one row per requested task, a fresh output directory and, for formal
# records, the corresponding classification.json read as a list.
# Output: H0/H1 Table 8 rows and the individual RCT enrollment comparisons.
export_table8 <- function(records, output_dir, classification = NULL) {
  required <- c("phase", "scenario_id", "profile_id", "rule_id", "test_only",
                "status", "stage2_started", "n_s", "n_e", "n_cc", "n_cc_final", "n_new", "M")
  if (!is.data.frame(records) || !all(required %in% names(records))) {
    stop("Supply saved trial records with task, decision and enrollment fields.", call. = FALSE)
  }
  if (!is.character(output_dir) || length(output_dir) != 1L || is.na(output_dir) ||
      !nzchar(output_dir) || file.exists(output_dir)) {
    stop("Table 8 requires a fresh output directory.", call. = FALSE)
  }
  complete <- records$status %in% "completed"
  # Partial enrollment from an interrupted trial is not a realized total.
  records$n_new[!complete] <- NA
  groups <- summarize_trial_records(records)$groups
  if (nrow(groups) != 2L || !setequal(groups$scenario_id, c("H0", "H1")) ||
      any(vapply(groups[c("phase", "profile_id", "rule_id")],
                 function(x) length(unique(x)) != 1L, logical(1)))) {
    stop("Table 8 needs H0 and H1 records for a single phase, profile and rule.", call. = FALSE)
  }
  groups <- groups[match(c("H0", "H1"), groups$scenario_id), , drop = FALSE]
  joint_classification <- .table8_validation_classification(records, groups, classification)

  enrolled <- records[complete, , drop = FALSE]
  stage2 <- enrolled$stage2_started %in% TRUE
  if (anyNA(enrolled[c("n_s", "n_e", "n_cc")]) ||
      any(enrolled$n_new != enrolled$n_s + enrolled$n_e + enrolled$n_cc) ||
      any(enrolled$n_e[!stage2] != 0 | enrolled$n_cc[!stage2] != 0) ||
      anyNA(enrolled$M[stage2]) || anyNA(enrolled$n_cc_final[stage2]) ||
      any(enrolled$M[stage2] <= 0 | enrolled$n_e[stage2] != enrolled$M[stage2]) ||
      any(enrolled$n_cc[stage2] != enrolled$n_cc_final[stage2])) {
    stop("Completed enrollment does not match the recorded Stage 1/Stage 2 path.",
         call. = FALSE)
  }
  n_ref <- rep(NA_real_, nrow(records))
  n_ref[complete] <- enrolled$n_s + ifelse(stage2, 2 * enrolled$M, 0)
  pairs <- data.frame(task_id = records$task_id, scenario_id = records$scenario_id,
    status = records$status, n_ref = n_ref, n_new = records$n_new,
    reduction_vs_rct = n_ref - records$n_new, stringsAsFactors = FALSE)
  mean_reduction <- vapply(groups$scenario_id, function(scenario) {
    values <- pairs$reduction_vs_rct[pairs$scenario_id == scenario]
    if (anyNA(values)) NA_real_ else mean(values)
  }, numeric(1), USE.NAMES = FALSE)

  table <- data.frame(scenario_id = groups$scenario_id, rule_id = groups$rule_id,
    R_requested = groups$R_requested,
    stage1_positive_probability = groups$stage1_positive_probability,
    stage2_positive_probability = groups$stage2_positive_probability,
    positive_probability = groups$positive_probability, positive_mcse = groups$positive_mcse,
    positive_lower = groups$positive_lower, positive_upper = groups$positive_upper,
    expected_total_enrollment = groups$expected_total_enrollment,
    mean_reduction_vs_rct = mean_reduction, enrollment_evaluable = groups$enrollment_known,
    unresolved_probability = groups$decisions_unknown / groups$R_requested,
    joint_validation_classification = joint_classification, stringsAsFactors = FALSE)

  if (!dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)) {
    stop("Cannot create a fresh Table 8 output directory.", call. = FALSE)
  }
  paths <- c(table = file.path(output_dir, "table8.csv"),
             pairs = file.path(output_dir, "table8_rct_pairs.csv"))
  utils::write.csv(table, paths[["table"]], row.names = FALSE, na = "")
  utils::write.csv(pairs, paths[["pairs"]], row.names = FALSE, na = "")
  invisible(list(table = table, pairs = pairs, paths = paths))
}
