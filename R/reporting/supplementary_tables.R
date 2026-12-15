# Deterministic Tables S3/S4 from saved results. No simulator, RNG or bootstrap.
.supp_diag_read <- function(x, name) {
  if (is.character(x) && length(x) == 1L && file.exists(x)) {
    x <- utils::read.csv(x, stringsAsFactors = FALSE, na.strings = c("", "NA"))
  }
  if (!is.data.frame(x) || anyDuplicated(names(x))) stop(name, " must be a data frame or CSV.")
  x
}
.supp_diag_require <- function(x, fields, name) {
  missing <- setdiff(fields, names(x))
  if (length(missing)) stop(name, " is missing: ", paste(missing, collapse = ", "))
}
.supp_diag_flag <- function(x, name) {
  if (!is.logical(x)) stop(name, " must be logical, with NA retained as unknown.")
  x
}
.supp_diag_numeric <- function(x, name) {
  if ((!is.numeric(x) && !all(is.na(x))) || any(!is.na(x) & !is.finite(x))) {
    stop(name, " must be finite numeric or NA.")
  }
  as.numeric(x)
}
.supp_diag_rate <- function(event) {
  n <- length(event); known <- sum(!is.na(event)); positive <- sum(event %in% TRUE)
  c(denominator = n, known = known, events = positive, unknown = n - known,
    percent = if (n && known == n) 100 * positive / n else NA_real_,
    lower_percent = if (n) 100 * positive / n else NA_real_,
    upper_percent = if (n) 100 * (positive + n - known) / n else NA_real_)
}
.supp_diag_primary <- function(records, tasks) {
  records <- .supp_diag_read(records, "primary_records")
  tasks <- .supp_diag_read(tasks, "primary_tasks")
  id <- c("packet_id", "task_id", "setting_id", "scenario_id", "replicate_id")
  .supp_diag_require(tasks, c(id, "status", "expected_methods", "lambda", "baseline_profile", "sensitivity", "test_only"), "primary_tasks")
  .supp_diag_require(records, c(id, "method", "execution_status", "M", "n_cc_final", "recruitment_evaluable",
    "final_cc_only", "ate", "estimate_available", "se", "ci_available", "ci_level", "test_only"), "primary_records")
  if (!nrow(tasks) || anyNA(tasks[id]) || anyNA(records[c(id, "method")]) ||
      anyDuplicated(tasks$packet_id) || anyDuplicated(tasks$task_id) ||
      any(!tasks$scenario_id %in% c("H0", "H1")) ||
      any(!tasks$status %in% c("completed", "failed", "execution_error", "not_started", "running"))) {
    stop("Invalid or duplicate primary requested tasks.")
  }
  .supp_diag_flag(tasks$test_only, "task test_only")
  .supp_diag_flag(records$test_only, "record test_only")
  if (anyNA(tasks$test_only) || length(unique(tasks$test_only)) != 1L ||
      anyNA(records$test_only) || any(records$test_only != tasks$test_only[[1L]])) stop("Mixed primary qualification.")
  expected <- strsplit(as.character(tasks$expected_methods), "|", fixed = TRUE)
  if (anyNA(tasks$expected_methods) || any(!lengths(expected)) ||
      any(!unlist(expected, use.names = FALSE) %in% c("support", "matching", "planning_only", "rct_only")) ||
      any(vapply(expected, anyDuplicated, integer(1)) > 0L)) stop("Invalid expected primary methods.")
  wanted <- paste(rep(tasks$packet_id, lengths(expected)), unlist(expected, use.names = FALSE), sep = "\r")
  completed <- rep(tasks$status == "completed", lengths(expected))
  actual <- paste(records$packet_id, records$method, sep = "\r")
  ix <- match(records$packet_id, tasks$packet_id)
  if (anyNA(ix) || anyDuplicated(actual) || !setequal(actual, wanted[completed]) ||
      any(records$execution_status != "completed") ||
      any(vapply(id, function(k) any(records[[k]] != tasks[[k]][ix]), logical(1)))) {
    stop("Primary method rows must exactly match completed requested tasks.")
  }
  shared_fields <- c("lambda", "baseline_profile", "sensitivity", "M", "n_S", "x", "n_H", "B", "B_boot",
    "alpha_star", "manuscript_commit", "M_source", "calibration_status", "validation_status",
    "calibration_id", "validation_id", "frozen_design_id", "rule_id")
  for (k in shared_fields) {
    if (k %in% names(records) && k %in% names(tasks) &&
        !isTRUE(all.equal(records[[k]], tasks[[k]][ix], check.attributes = FALSE, tolerance = 0))) {
      stop("Primary records/tasks disagree on ", k)
    }
  }
  for (k in c("M", "n_cc_final", "ate", "se", "ci_level")) records[[k]] <- .supp_diag_numeric(records[[k]], k)
  for (k in c("recruitment_evaluable", "final_cc_only", "estimate_available", "ci_available")) {
    records[[k]] <- .supp_diag_flag(records[[k]], k)
  }
  if (any(!is.finite(records$M) | records$M <= 0 | records$M != floor(records$M)) ||
      any(!is.na(records$n_cc_final) & (records$n_cc_final < 0 | records$n_cc_final > records$M |
          records$n_cc_final != floor(records$n_cc_final))) ||
      any(records$recruitment_evaluable %in% TRUE & is.na(records$n_cc_final)) ||
      any(records$estimate_available %in% TRUE & !is.finite(records$ate))) stop("Invalid primary estimates or enrollment.")
  ci <- records$ci_available %in% TRUE
  if (any(!is.finite(records$ci_level[ci]) | records$ci_level[ci] != .95) ||
      any(!is.finite(records$se[ci]) | records$se[ci] <= 0) || any(!is.finite(records$ate[ci])) ||
      any(!records$estimate_available[ci] %in% TRUE)) {
    stop("S4 valid-CI runs require finite estimates/SE and 95% intervals.")
  }
  if ("analysis_branch" %in% names(records)) {
    known <- !is.na(records$final_cc_only) & records$analysis_branch %in% c("hybrid", "cc_only")
    if (any(records$final_cc_only[known] != (records$analysis_branch[known] == "cc_only"))) {
      stop("Primary final_cc_only disagrees with the final branch.")
    }
  }
  if (!tasks$test_only[[1L]]) {
    fixed <- c(n_S = 70, x = 42, M = 155, n_H = 300, B = 1000, B_boot = 1000, alpha_star = .05)
    qualification <- c("manuscript_commit", "calibration_id", "validation_id", "frozen_design_id", "rule_id")
    fields <- c(names(fixed), "M_source", "calibration_status", "validation_status", qualification)
    .supp_diag_require(tasks, fields, "formal primary tasks")
    .supp_diag_require(records, fields, "formal primary records")
    if (any(vapply(names(fixed), function(k) anyNA(tasks[[k]]) || any(tasks[[k]] != fixed[[k]]), logical(1))) ||
        anyNA(tasks[c("M_source", "calibration_status", "validation_status", qualification)]) ||
        any(vapply(tasks[qualification], function(z) length(unique(z)) != 1L || any(!nzchar(z)), logical(1))) ||
        any(tasks$M_source != "validated_aim2" | tasks$calibration_status != "calibrated" |
            tasks$validation_status != "passing")) stop("Formal primary diagnostic qualification differs.")
  }
  list(records = records, tasks = tasks, test_only = tasks$test_only[[1L]])
}
.supp_diag_s3_row <- function(scope, scenario, overlap, method, requested, completed, use, cap,
    test_only, entry_unknown = 0L, reasons = character(), numerical = NA_integer_) {
  a <- .supp_diag_rate(use); b <- .supp_diag_rate(cap)
  status <- if (!requested) "not_requested" else if (entry_unknown || completed != requested) "incomplete_execution" else "complete"
  if (entry_unknown) a[c("percent", "lower_percent", "upper_percent")] <- b[c("percent", "lower_percent", "upper_percent")] <- NA_real_
  known_reasons <- reasons[!is.na(reasons) & nzchar(reasons)]
  reason_text <- if (length(known_reasons)) paste(names(table(known_reasons)), as.integer(table(known_reasons)), sep = "=", collapse = " | ") else NA_character_
  data.frame(scope = scope, scenario_id = scenario, overlap = overlap, method = method,
    R_requested = requested, R_completed = completed, denominator = length(use),
    stage2_entry_unknown = entry_unknown, final_cc_only_n = unname(a["events"]),
    final_cc_only_known_n = unname(a["known"]), final_cc_only_unknown_n = unname(a["unknown"]),
    final_cc_only_pct = unname(a["percent"]), final_cc_only_lower_pct = unname(a["lower_percent"]),
    final_cc_only_upper_pct = unname(a["upper_percent"]), cap_reached_n = unname(b["events"]),
    cap_known_n = unname(b["known"]), cap_unknown_n = unname(b["unknown"]),
    cap_reached_pct = unname(b["percent"]), cap_lower_pct = unname(b["lower_percent"]),
    cap_upper_pct = unname(b["upper_percent"]), numerical_fallback_n = numerical,
    fallback_reasons = reason_text, execution_status = status,
    measurement_status = if (entry_unknown || a["unknown"] || b["unknown"]) "unknown_measurements" else "known",
    test_only = test_only, stringsAsFactors = FALSE, row.names = NULL)
}
.supp_diag_validation <- function(records, primary_test_only) {
  if (is.null(records)) return(NULL)
  records <- .supp_diag_read(records, "validation_records")
  .supp_diag_require(records, c("task_id", "scenario_id", "status", "stage2_started", "M", "n_cc_final",
    "analysis_status", "fallback_reason", "phase", "test_only"), "validation_records")
  .supp_diag_flag(records$test_only, "validation test_only")
  .supp_diag_flag(records$stage2_started, "stage2_started")
  if (!nrow(records) || anyNA(records[c("task_id", "scenario_id", "status", "phase", "test_only")]) ||
      anyDuplicated(records$task_id) || any(!records$scenario_id %in% c("H0", "H1")) ||
      any(!records$status %in% c("completed", "failed", "execution_error", "not_started", "running")) ||
      any(records$test_only != primary_test_only)) stop("Invalid or mixed validation requested records.")
  if ((!primary_test_only && any(records$phase != "validation")) ||
      (primary_test_only && any(!records$phase %in% c("validation", "validation_debug")))) {
    stop("S3 complete-design rows require validation records, not calibration records.")
  }
  for (k in c("M", "n_cc_final")) records[[k]] <- .supp_diag_numeric(records[[k]], k)
  entered <- records$stage2_started %in% TRUE
  if (any(!is.finite(records$M[entered]) | records$M[entered] <= 0 | records$M[entered] != floor(records$M[entered])) ||
      any(!is.na(records$n_cc_final[entered]) & (records$n_cc_final[entered] < 0 |
        records$n_cc_final[entered] > records$M[entered] | records$n_cc_final[entered] != floor(records$n_cc_final[entered])))) {
    stop("Validation Stage 2 target/enrollment is invalid.")
  }
  if (!primary_test_only) {
    .supp_diag_require(records, c("B", "B_boot", "n_s", "rule_id"), "formal validation records")
    if (anyNA(records[c("B", "B_boot", "rule_id")]) || any(records$B != 1000 | records$B_boot != 1000) ||
        length(unique(records$rule_id)) != 1L || anyNA(records$n_s[records$status == "completed"]) ||
        any(records$n_s[records$status == "completed"] != 70) ||
        any(table(factor(records$scenario_id, levels = c("H0", "H1"))) != 4000L)) {
      stop("Formal validation diagnostic budget or frozen rule differs.")
    }
  }
  records
}

summarize_supplementary_diagnostics <- function(primary_records, primary_tasks, validation_records = NULL) {
  p <- .supp_diag_primary(primary_records, primary_tasks)
  records <- p$records; tasks <- p$tasks; test_only <- p$test_only
  stable <- tasks$baseline_profile == "stable" & is.na(tasks$sensitivity)
  rix <- match(records$packet_id, tasks$packet_id)
  records <- records[stable[rix], , drop = FALSE]; tasks <- tasks[stable, , drop = FALSE]
  overlaps <- c(high = .80, moderate = .50, low = .20)
  ec <- c("support", "matching", "planning_only")
  s3 <- s4 <- list()
  for (scenario in c("H0", "H1")) for (overlap in names(overlaps)) {
    tt <- tasks[tasks$scenario_id == scenario & tasks$lambda == overlaps[[overlap]], , drop = FALSE]
    for (method in c(ec, "rct_only")) {
      requested <- tt[vapply(strsplit(as.character(tt$expected_methods), "|", fixed = TRUE),
        function(z) method %in% z, logical(1)), , drop = FALSE]
      g <- records[records$packet_id %in% requested$packet_id & records$method == method, , drop = FALSE]
      n <- nrow(requested); ix <- match(requested$packet_id, g$packet_id)
      if (method %in% ec) {
        use <- g$final_cc_only[ix]
        cap <- rep(NA, n); known <- !is.na(ix) & g$recruitment_evaluable[ix] %in% TRUE
        cap[known] <- g$n_cc_final[ix[known]] == g$M[ix[known]]
        numerical <- if ("final_fallback_used" %in% names(g)) {
          flag <- .supp_diag_flag(g$final_fallback_used, "final_fallback_used")
          if (anyNA(flag)) NA_integer_ else sum(flag)
        } else NA_integer_
        reasons <- if ("fallback_reason" %in% names(g)) g$fallback_reason[g$final_cc_only %in% TRUE] else character()
        s3[[length(s3) + 1L]] <- .supp_diag_s3_row("fixed_input", scenario, overlap, method,
          n, nrow(g), use, cap, test_only, reasons = reasons, numerical = numerical)
      }
      if (method == "rct_only" && overlap != "moderate") next
      estimable <- g$estimate_available %in% TRUE & is.finite(g$ate)
      valid_se <- g$ci_available %in% TRUE & is.finite(g$se)
      s4[[length(s4) + 1L]] <- data.frame(scenario_id = scenario,
        overlap = if (method == "rct_only") "moderate" else overlap, method = method,
        R_requested = n, R_completed = nrow(g), empirical_sd_n = sum(estimable),
        empirical_ate_sd_pp = if (sum(estimable) >= 2L) 100 * stats::sd(g$ate[estimable]) else NA_real_,
        bootstrap_se_n = sum(valid_se), mean_bootstrap_se_pp = if (any(valid_se)) 100 * mean(g$se[valid_se]) else NA_real_,
        execution_status = if (!n) "not_requested" else if (nrow(g) == n) "complete" else "incomplete_execution",
        test_only = test_only, stringsAsFactors = FALSE)
    }
  }
  v <- .supp_diag_validation(validation_records, test_only)
  if (!is.null(v) && !test_only &&
      !identical(as.character(unique(v$rule_id)), as.character(unique(p$tasks$rule_id)))) {
    stop("Validation and primary diagnostics belong to different frozen rules.")
  }
  validation_budget <- !is.null(v) && all(table(factor(v$scenario_id, levels = c("H0", "H1"))) == 4000L)
  for (scenario in c("H0", "H1")) {
    if (is.null(v)) {
      row <- .supp_diag_s3_row("independent_validation", scenario, "moderate", "support",
        0L, 0L, logical(), logical(), test_only)
      row$execution_status <- "not_supplied"
      row$measurement_status <- "not_supplied"
    } else {
      g <- v[v$scenario_id == scenario, , drop = FALSE]
      h <- g[g$stage2_started %in% TRUE, , drop = FALSE]
      finished <- h$status == "completed"
      use <- rep(NA, nrow(h))
      use[finished & h$analysis_status %in% "cc_only"] <- TRUE
      use[finished & h$analysis_status %in% "hybrid"] <- FALSE
      if ("final_cc_only" %in% names(h)) {
        explicit <- .supp_diag_flag(h$final_cc_only, "validation final_cc_only")
        if (any(!is.na(use) & !is.na(explicit) & use != explicit)) stop("Validation CC-only indicators disagree.")
        use[!is.na(explicit)] <- explicit[!is.na(explicit)]
      }
      cap <- rep(NA, nrow(h))
      recruitment <- if ("recruitment_evaluable" %in% names(h)) {
        .supp_diag_flag(h$recruitment_evaluable, "validation recruitment_evaluable") %in% TRUE
      } else finished
      known <- recruitment & is.finite(h$n_cc_final)
      cap[known] <- h$n_cc_final[known] == h$M[known]
      row <- .supp_diag_s3_row("independent_validation", scenario, "moderate", "support",
        nrow(g), sum(g$status == "completed"), use, cap, test_only,
        entry_unknown = sum(is.na(g$stage2_started)), reasons = h$fallback_reason[use %in% TRUE])
    }
    s3[[length(s3) + 1L]] <- row
  }
  s3 <- do.call(rbind, s3); s4 <- do.call(rbind, s4)
  rownames(s3) <- rownames(s4) <- NULL
  primary_budget <- all(s4$R_requested == 2000L)
  status <- data.frame(table = c("tableS3_fallback_limits", "tableS4_bootstrap_se"),
    requested_cells = c(nrow(s3), nrow(s4)),
    complete_cells = c(sum(s3$execution_status == "complete"), sum(s4$execution_status == "complete")),
    execution_status = c(if (all(s3$execution_status == "complete")) "complete" else "incomplete",
      if (all(s4$execution_status == "complete")) "complete" else "incomplete"),
    measurement_status = c(if (all(s3$measurement_status == "known")) "known" else "unknown_or_missing",
      if (all(s4$empirical_sd_n >= 2L & s4$bootstrap_se_n > 0L)) "evaluable" else "unavailable_cells"),
    manuscript_budget_met = c(primary_budget && validation_budget, primary_budget),
    test_only = test_only, stringsAsFactors = FALSE)
  list(tableS3_fallback_limits = s3, tableS4_bootstrap_se = s4, status = status)
}

export_supplementary_diagnostics <- function(primary_records, primary_tasks, validation_records = NULL, output_dir) {
  if (!is.character(output_dir) || length(output_dir) != 1L || is.na(output_dir) ||
      !nzchar(output_dir) || file.exists(output_dir)) stop("Use a new supplementary diagnostics output directory.")
  result <- summarize_supplementary_diagnostics(primary_records, primary_tasks, validation_records)
  if (!dir.create(output_dir, recursive = TRUE)) stop("Cannot create diagnostics output directory.")
  for (name in names(result)) utils::write.csv(result[[name]], file.path(output_dir,
    if (name == "status") "diagnostics_status.csv" else paste0(name, ".csv")), row.names = FALSE, na = "")
  invisible(result)
}
