# Tables 3–7 and lock-timing sensitivity, Overleaf 1111 Sections 7.1–7.2 and S5.
# Inputs are saved method rows and the complete requested-packet status table.
# Reporting does not load a simulator, allocate random streams, or change saved inputs.

.aim1_table_read <- function(value, label) {
  if (is.character(value) && length(value) == 1L && file.exists(value)) {
    value <- utils::read.csv(value, stringsAsFactors = FALSE, na.strings = c("", "NA"))
  }
  if (!is.data.frame(value) || anyDuplicated(names(value))) {
    stop(label, " must be a data frame or CSV.", call. = FALSE)
  }
  value
}

.aim1_lock_timing_kappa <- c(kappa_030 = .30, kappa_070 = .70)

.aim1_table_requested <- function(records, tasks) {
  identity <- c("packet_id", "task_id", "setting_id", "scenario_id", "replicate_id")
  config <- c("manuscript_commit", "n_S", "x", "M", "n_H", "B", "B_boot", "alpha_star",
    "test_only", "M_source", "calibration_status", "validation_status")
  qualification <- c("calibration_id", "validation_id", "frozen_design_id", "rule_id")
  setting <- c("lambda", "baseline_profile", "sensitivity")
  if (!all(c(identity, "status") %in% names(tasks)) || !nrow(tasks) ||
      !all(c(identity, "method", "execution_status") %in% names(records)) ||
      anyNA(tasks[identity]) || anyNA(records[c(identity, "method")]) ||
      anyDuplicated(tasks$packet_id) || any(!tasks$scenario_id %in% c("H0", "H1")) ||
      any(!tasks$status %in% c("not_started", "running", "completed", "execution_error", "failed"))) {
    stop("Supply unique requested packets, their task statuses and identified method records.",
      call. = FALSE)
  }
  packet <- match(records$packet_id, tasks$packet_id)
  if (anyNA(packet) || any(!tasks$status[packet] %in% "completed") ||
      any(!records$execution_status %in% "completed") ||
      any(vapply(identity, function(field) {
        !all(records[[field]] == tasks[[field]][packet])
      }, logical(1)))) {
    stop("Method records must belong to matching completed requested packets.", call. = FALSE)
  }

  # Older stable-debug manifests lack setting metadata. Infer it only when the
  # saved rows for that setting give a unique value.
  for (field in c(config, qualification, setting)) {
    supplied <- field %in% names(records)
    if (!field %in% names(tasks)) {
      if (!supplied || field %in% c("baseline_profile", "sensitivity") && !nrow(records)) {
        if (field == "baseline_profile") tasks[[field]] <- "stable"
        if (field == "sensitivity" || field %in% qualification) tasks[[field]] <- NA_character_
      } else {
        from <- records[[field]]
        by_setting <- split(from, records$setting_id)
        index <- match(tasks$setting_id, names(by_setting))
        if (anyNA(index) || any(lengths(lapply(by_setting, unique)) != 1L)) {
          stop("Supply ", field, " in task_status for every requested setting.", call. = FALSE)
        }
        tasks[[field]] <- unlist(lapply(by_setting[index], function(z) z[[1L]]), use.names = FALSE)
      }
    }
    if (!field %in% names(tasks)) stop("Missing Aim 1 reporting input: ", field, ".", call. = FALSE)
    if (supplied) {
      from <- records[[field]]
      to <- tasks[[field]][packet]
      known <- !is.na(from)
      if (any(is.na(from) != is.na(to)) || any(from[known] != to[known])) {
        stop("Method records and task status disagree on ", field, ".", call. = FALSE)
      }
    }
  }
  if (anyNA(tasks[config]) ||
      any(vapply(tasks[c(config, qualification)], function(z) length(unique(z)) != 1L, logical(1))) ||
      !is.logical(tasks$test_only) || !is.numeric(tasks$lambda) ||
      any(!is.finite(tasks$lambda) | tasks$lambda < 0 | tasks$lambda > 1)) {
    stop("Use one versioned fixed-input specification and explicit overlap values.", call. = FALSE)
  }
  for (field in c("n_S", "x", "M", "n_H", "B", "B_boot", "alpha_star")) {
    z <- tasks[[field]]
    minimum <- if (field == "n_H") 0 else if (field == "alpha_star") .Machine$double.eps else 1
    if (!is.numeric(z) || any(!is.finite(z) | z < minimum) ||
        (field == "alpha_star" && any(z >= 1)) ||
        (field != "alpha_star" && any(z != floor(z)))) {
      stop("Invalid fixed-input specification: ", field, ".", call. = FALSE)
    }
  }
  formal <- !tasks$test_only[[1L]]
  if (!formal && (tasks$M_source[[1L]] == "validated_aim2" ||
      tasks$validation_status[[1L]] == "passing")) {
    stop("Test-only records cannot claim validated Aim 2 provenance.", call. = FALSE)
  }
  if (formal && (anyNA(tasks[qualification]) ||
      any(!nzchar(unlist(tasks[1L, qualification], use.names = FALSE))) ||
      tasks$M_source[[1L]] != "validated_aim2" || tasks$calibration_status[[1L]] != "calibrated" ||
      tasks$validation_status[[1L]] != "passing" ||
      any(unlist(tasks[1L, c("n_S", "x", "n_H", "B", "B_boot", "alpha_star")], use.names = FALSE) !=
        c(70, 42, 300, 1000, 1000, .05)))) {
    stop("Qualified Aim 1 tables require the manuscript inputs and passing frozen-rule provenance.",
      call. = FALSE)
  }

  sensitivity <- c("kappa_030", "kappa_070", "no_truncation", "omit_x5", "historical_minus_020",
    "historical_plus_020", "rho_min_025", "mild_baseline_shift")
  shift <- tasks$sensitivity %in% "mild_baseline_shift"
  if (any(!is.na(tasks$sensitivity) & !tasks$sensitivity %in% sensitivity) ||
      !identical(tasks$baseline_profile, ifelse(shift, "mild_baseline_shift", "stable")) ||
      any(!is.na(tasks$sensitivity) & tasks$lambda != .50)) {
    stop("Unknown or inconsistent Aim 1 sensitivity setting.", call. = FALSE)
  }
  tasks$conduct_id <- if ("conduct_id" %in% names(tasks)) as.character(tasks$conduct_id) else
    rep(NA_character_, nrow(tasks))
  record_conduct_id <- if ("conduct_id" %in% names(records)) as.character(records$conduct_id) else
    rep(NA_character_, nrow(records))
  if (!identical(record_conduct_id, tasks$conduct_id[packet]) ||
      any(!is.na(tasks$conduct_id) & (!nzchar(tasks$conduct_id) |
        !tasks$sensitivity %in% names(.aim1_lock_timing_kappa)))) {
    stop("Invalid or inconsistent Aim 1 shared conduct identity.", call. = FALSE)
  }
  methods <- c("support", "matching", "planning_only", "rct_only")
  expected <- lapply(seq_len(nrow(tasks)), function(i) {
    if (is.na(tasks$sensitivity[i])) methods else if (shift[i]) c("support", "planning_only") else "support"
  })
  requested <- tasks[rep(seq_len(nrow(tasks)), lengths(expected)), , drop = FALSE]
  requested$method <- unlist(expected, use.names = FALSE)
  key <- function(x) paste(x$packet_id, x$method, sep = "\r")
  actual <- key(records)
  wanted <- key(requested)
  if (anyDuplicated(actual) || !setequal(actual, wanted[requested$status == "completed"])) {
    stop("Completed packets must have one record for each requested method.", call. = FALSE)
  }
  measure <- c("planning_ess", "n_cc_plan", "ess_op", "final_ec_ess", "n_e_final", "n_cc_final",
    "checkpoint_index", "n_e_op", "n_cc_op", "overshoot_e", "overshoot_cc",
    "lock_index", "n_e_lock", "n_cc_lock", "n_locked_ec", "true_ate", "ate", "se", "ci_level",
    "ci_lower", "ci_upper", "phi2")
  flag <- c("decision_known", "ci_available", "recruitment_evaluable")
  if (!all(c(measure, flag) %in% names(records))) {
    stop("Missing Aim 1 result fields for Tables 3–7.", call. = FALSE)
  }
  for (field in measure) {
    z <- records[[field]]
    if ((!is.numeric(z) && !all(is.na(z))) || any(!is.na(z) & !is.finite(z))) {
      stop("Invalid Aim 1 numeric field: ", field, ".", call. = FALSE)
    }
  }
  for (field in flag) {
    if (!is.logical(records[[field]]) || anyNA(records[[field]])) {
      stop("Each completed method must declare ", field, ".", call. = FALSE)
    }
  }
  if (any(!records$phi2[records$decision_known] %in% 0:1) ||
      any(!is.na(records$phi2[!records$decision_known]))) {
    stop("Known and unresolved decisions must be recorded separately.", call. = FALSE)
  }

  truth_key <- paste(records$scenario_id, tasks$baseline_profile[packet], sep = "\r")
  if (any(vapply(split(records$true_ate, truth_key), function(z) {
    known <- z[!is.na(z)]
    length(known) > 1L && max(known) - min(known) > 1e-12
  }, logical(1)))) {
    stop("True ATE must agree within each scenario and baseline profile.", call. = FALSE)
  }

  ci <- records[records$ci_available, , drop = FALSE]
  width <- stats::qnorm(.975) * ci$se
  if (any(!is.na(records$ci_level) & records$ci_level != .95) ||
      anyNA(ci[c("ci_level", "ci_lower", "ci_upper", "ate", "se", "true_ate")]) ||
      any(ci$se <= 0 |
        abs(ci$ci_lower - (ci$ate - width)) > 1e-9 |
        abs(ci$ci_upper - (ci$ate + width)) > 1e-9)) {
    stop("Primary coverage requires verified 95% Wald intervals. Supply corrected records; legacy 90% rows cannot be pooled.",
      call. = FALSE)
  }
  recruited <- records[records$recruitment_evaluable, , drop = FALSE]
  target <- tasks$M[packet][records$recruitment_evaluable]
  rct <- recruited$method == "rct_only"
  plan_only <- recruited$method == "planning_only"
  if (anyNA(recruited[c("n_e_final", "n_cc_final", "n_cc_plan")]) ||
      any(recruited$n_e_final != target | recruited$n_cc_plan < 1 |
          recruited$n_cc_final < recruited$n_cc_plan | recruited$n_cc_final > target) ||
      any(recruited$n_cc_final[rct] != target[rct]) ||
      any(recruited$n_cc_final[plan_only] != recruited$n_cc_plan[plan_only])) {
    stop("Enrollment is inconsistent with the fixed M, RCT or CC commitment.", call. = FALSE)
  }
  for (field in c(measure, flag)) requested[[field]] <- records[[field]][match(wanted, actual)]
  requested
}

.aim1_table_cell <- function(g) {
  count <- nrow(g)
  method <- g$method[[1L]]
  is_op <- method %in% c("support", "matching")
  is_ec <- method != "rct_only"
  op <- if (is_op) g$ess_op else rep(NA_real_, count)
  final <- if (is_ec) g$final_ec_ess else rep(NA_real_, count)
  delta <- op - g$planning_ess
  operational <- function(field) if (is_op) g[[field]] else numeric()
  recruited <- g$recruitment_evaluable %in% TRUE
  cc <- g$n_cc_final[recruited]
  n2 <- g$n_e_final[recruited] + cc
  topup <- if (is_ec) cc > g$n_cc_plan[recruited] else logical()
  ci <- g$ci_available %in% TRUE
  known <- g$decision_known %in% TRUE
  positive <- sum(g$phi2[known] == 1L)
  unresolved <- sum(!known)
  p <- if (unresolved == 0L) positive / count else NA_real_
  error <- 100 * (g$ate - g$true_ate)
  summary <- function(x) c(n = sum(!is.na(x)), mean = if (all(is.na(x))) NA_real_ else mean(x, na.rm = TRUE),
    sd = stats::sd(x, na.rm = TRUE))
  average <- function(x) summary(x)[["mean"]]
  spread <- function(x) summary(x)[["sd"]]
  moments <- function(values) {
    stats <- lapply(values, summary)
    setNames(unlist(stats, use.names = FALSE),
      as.vector(outer(c("n", "mean", "sd"), names(values), paste, sep = "_")))
  }
  fields <- c("scenario_id", "lambda", "baseline_profile", "sensitivity", "method",
    "n_S", "x", "M", "n_H", "B", "B_boot", "alpha_star", "manuscript_commit", "test_only",
    "M_source", "calibration_status", "validation_status",
    "calibration_id", "validation_id", "frozen_design_id", "rule_id")
  base <- as.list(g[1L, fields])
  complete <- sum(g$status == "completed")
  base$overlap <- c("high", "moderate", "low")[match(base$lambda, c(.80, .50, .20))]
  base$R_requested <- count
  base$R_completed <- complete
  base$R_execution_failed <- sum(g$status %in% c("execution_error", "failed"))
  base$R_pending <- count - complete - base$R_execution_failed
  base$execution_status <- if (complete == count) "complete" else "incomplete_execution"
  metrics <- c(as.list(moments(list(planning_ess = g$planning_ess, n_cc_plan = g$n_cc_plan,
    initial_e_pct = 100 * g$M / (g$M + g$n_cc_plan), ess_op = op, final_ess = final, delta_ess = delta,
    n_cc_final = cc, N2 = n2, n_e_op = operational("n_e_op"), n_cc_op = operational("n_cc_op"),
    overshoot_e = operational("overshoot_e"), overshoot_cc = operational("overshoot_cc"),
    remaining_cc = if (is_op) cc - g$n_cc_op[recruited] else numeric(),
    checkpoint_index = operational("checkpoint_index"), lock_index = g$lock_index, n_e_lock = g$n_e_lock,
    n_cc_lock = g$n_cc_lock, n_locked_ec = g$n_locked_ec))),
    list(delta_ess_mae = average(abs(delta)), delta_ess_rmse = sqrt(average(delta^2)),
      shortfall_pct = 100 * average(delta < 0),
      topup_evaluable = if (is_ec) length(topup) else NA_integer_,
      topup_pct = 100 * average(topup),
      rct_reference_N2 = 2 * base$M,
      mean_saved_n = 2 * base$M - average(n2),
      saving_pct = 100 * (1 - average(n2) / (2 * base$M)),
      positive_n = positive, unresolved_n = unresolved,
      rejection_pct = 100 * p, rejection_mcse_pp = 100 * sqrt(p * (1 - p) / count),
      rejection_lower_pct = 100 * positive / count,
      rejection_upper_pct = 100 * (positive + unresolved) / count,
      estimation_evaluable = sum(!is.na(error)), mean_ate = average(g$ate),
      ate_bias_pp = average(error), ate_rmse_pp = sqrt(average(error^2)),
      ci_level = .95, valid_CI_n = sum(ci),
      CI_coverage_pct = 100 * average(g$ci_lower[ci] <= g$true_ate[ci] & g$true_ate[ci] <= g$ci_upper[ci]),
      CI_availability = sum(ci) / count, empirical_ate_sd = spread(g$ate),
      mean_bootstrap_se = average(g$se)))
  as.data.frame(c(base, metrics), stringsAsFactors = FALSE)
}

.aim1_lock_timing_pairs <- function(data) {
  candidates <- data[!is.na(data$conduct_id), , drop = FALSE]
  shared_fields <- c("planning_ess", "n_cc_plan", "ess_op", "n_e_final", "n_cc_final",
    "checkpoint_index", "n_e_op", "n_cc_op", "overshoot_e", "overshoot_cc", "lock_index",
    "n_e_lock", "n_cc_lock", "n_locked_ec", "recruitment_evaluable")
  collapse_pair <- function(pair) {
    if (anyDuplicated(pair$scenario_id) ||
        any(vapply(pair[c("setting_id", "sensitivity", "replicate_id", "method")],
          function(field) length(unique(field)) != 1L, logical(1)))) {
      stop("Aim 1 lock-timing conduct must identify one setting and replicate.", call. = FALSE)
    }
    if (nrow(pair) != 2L) return(NULL)

    completed <- which(pair$status == "completed")
    if (length(completed) == 2L && any(vapply(pair[shared_fields], function(field) {
      !isTRUE(all.equal(field[[1L]], field[[2L]], tolerance = 1e-12))
    }, logical(1)))) {
      stop("Aim 1 lock-timing scenarios disagree on shared conduct: ", pair$conduct_id[[1L]],
        call. = FALSE)
    }
    shared <- pair[if (length(completed)) completed[[1L]] else 1L, , drop = FALSE]
    if (!length(completed) && any(pair$status %in% c("execution_error", "failed"))) {
      shared$status <- "execution_error"
    }
    shared$both_completed <- length(completed) == 2L
    shared$final_ess_H0 <- pair$final_ec_ess[pair$scenario_id == "H0"]
    shared$final_ess_H1 <- pair$final_ec_ess[pair$scenario_id == "H1"]
    shared
  }
  do.call(rbind, lapply(split(candidates, candidates$conduct_id), collapse_pair))
}

.aim1_lock_timing_cell <- function(pairs) {
  cell <- .aim1_table_cell(pairs)
  cell$kappa <- unname(.aim1_lock_timing_kappa[[cell$sensitivity]])
  cell$R_both_scenarios_completed <- sum(pairs$both_completed)
  for (scenario in c("H0", "H1")) {
    field <- paste0("final_ess_", scenario)
    values <- pairs[[field]][!is.na(pairs[[field]])]
    cell[[paste0("n_", field)]] <- length(values)
    cell[[paste0("mean_", field)]] <- if (length(values)) mean(values) else NA_real_
    cell[[paste0("sd_", field)]] <- stats::sd(values)
  }
  cell
}

# Return numerical manuscript tables with separate columns for mean, SD and
# evaluable n. A table can be partially requested or incompletely executed.
summarize_aim1_tables <- function(method_records, task_status) {
  records <- .aim1_table_read(method_records, "method_records")
  tasks <- .aim1_table_read(task_status, "task_status")
  data <- .aim1_table_requested(records, tasks)
  keys <- paste(data$scenario_id, data$lambda, data$sensitivity, data$method, sep = "\r")
  cells <- do.call(rbind, lapply(split(data, keys), .aim1_table_cell))
  method_order <- match(cells$method, c("rct_only", "support", "matching", "planning_only"))
  cells <- cells[order(cells$scenario_id, cells$sensitivity, -cells$lambda, method_order,
    na.last = FALSE), , drop = FALSE]
  rownames(cells) <- NULL
  base <- names(cells)[seq_len(match("execution_status", names(cells)))]
  moments <- function(fields) as.vector(outer(c("n_", "mean_", "sd_"), fields, paste0))
  ess <- c(moments(c("ess_op", "final_ess", "delta_ess")), "delta_ess_mae", "delta_ess_rmse",
    "shortfall_pct")
  recruitment <- c(moments(c("n_cc_final", "N2")), "topup_evaluable", "topup_pct",
    "rct_reference_N2", "mean_saved_n", "saving_pct")
  trigger <- moments(c("n_e_op", "n_cc_op", "overshoot_e", "overshoot_cc", "remaining_cc",
    "checkpoint_index", "lock_index", "n_e_lock", "n_cc_lock", "n_locked_ec"))
  inference <- c("positive_n", "unresolved_n", "rejection_pct", "rejection_mcse_pp", "rejection_lower_pct",
    "rejection_upper_pct", "estimation_evaluable", "mean_ate", "ate_bias_pp", "ate_rmse_pp",
    "ci_level", "valid_CI_n", "CI_coverage_pct", "CI_availability")
  stable <- is.na(cells$sensitivity)
  displayed <- cells$method != "rct_only" | cells$lambda == .50
  table7 <- cells$lambda == .50 & cells$method %in% c("support", "planning_only") &
    (stable | cells$sensitivity %in% "mild_baseline_shift")
  pairs <- .aim1_lock_timing_pairs(data)
  paired_levels <- unique(pairs$sensitivity)
  if (!is.null(pairs)) {
    lock_cells <- do.call(rbind, lapply(split(pairs, pairs$sensitivity), .aim1_lock_timing_cell))
    rownames(lock_cells) <- NULL
  } else {
    lock_cells <- cells[FALSE, , drop = FALSE]
    for (field in c("kappa", "R_both_scenarios_completed",
        moments(c("final_ess_H0", "final_ess_H1")))) lock_cells[[field]] <- numeric()
  }
  lock_fields <- c("kappa", setdiff(base, "scenario_id"), "R_both_scenarios_completed",
    setdiff(ess, moments("final_ess")), moments(c("final_ess_H0", "final_ess_H1")),
    recruitment, trigger)
  sensitivity <- cells[!stable & !cells$sensitivity %in% "mild_baseline_shift",
    c(base, ess, recruitment, trigger, inference), drop = FALSE]
  # S5 also reports scenario-specific final CC and inference. Shared lock-timing
  # metrics appear once in lock_timing.csv.
  shared_sensitivity_fields <- setdiff(c(ess, recruitment, trigger),
    moments(c("final_ess", "n_cc_final")))
  sensitivity[sensitivity$sensitivity %in% paired_levels, shared_sensitivity_fields] <- NA_real_
  tables <- list(
    table3 = cells[stable & cells$method %in% c("support", "matching"),
      c(base, moments(c("planning_ess", "n_cc_plan", "initial_e_pct"))), drop = FALSE],
    table4 = cells[stable & cells$method != "rct_only", c(base, ess), drop = FALSE],
    table5 = cells[stable & displayed, c(base, recruitment, trigger), drop = FALSE],
    table6 = cells[stable & displayed, c(base, inference), drop = FALSE],
    table7 = cells[table7, c(base, "shortfall_pct", recruitment, inference), drop = FALSE],
    sensitivity = sensitivity,
    lock_timing = lock_cells[order(lock_cells$kappa), lock_fields, drop = FALSE])
  expected <- c(12L, 18L, 20L, 20L, 8L, 14L, 2L)
  status <- lapply(seq_along(tables), function(i) {
    rows <- tables[[i]]
    # Custom overlap previews remain visible but do not count as manuscript cells.
    prespecified <- rows[!is.na(rows$overlap), , drop = FALSE]
    filled <- nrow(prespecified)
    data.frame(table = names(tables)[i], test_only = data$test_only[[1L]],
      requested_cells = nrow(rows), prespecified_cells = filled, manuscript_cells = expected[i],
      request_status = if (!filled) "not_requested" else if (filled == expected[i]) "all_requested" else
        "partially_requested",
      execution_status = if (!nrow(rows)) "not_requested" else if (any(rows$R_completed < rows$R_requested))
        "incomplete_execution" else "complete",
      manuscript_budget_met = filled == expected[i] && all(prespecified$R_requested == 2000L),
      stringsAsFactors = FALSE)
  })
  status <- do.call(rbind, status)
  unpaired <- data$sensitivity %in% names(.aim1_lock_timing_kappa) &
    !data$conduct_id %in% pairs$conduct_id
  if (any(unpaired)) {
    row <- status$table == "lock_timing"
    status$request_status[row] <- if (length(paired_levels)) "partially_paired" else "unpaired_input"
    status$manuscript_budget_met[row] <- FALSE
  }
  c(tables, list(status = status))
}

# Write standalone CSVs to a new directory, without rerunning any replicate.
export_aim1_tables <- function(method_records, task_status, output_dir) {
  if (!is.character(output_dir) || length(output_dir) != 1L || is.na(output_dir) ||
      !nzchar(output_dir) || file.exists(path.expand(output_dir))) {
    stop("Aim 1 tables require a fresh output directory.", call. = FALSE)
  }
  tables <- summarize_aim1_tables(method_records, task_status)
  output_dir <- path.expand(output_dir)
  if (!dir.create(output_dir, recursive = TRUE)) stop("Cannot create Aim 1 table directory.", call. = FALSE)
  paths <- setNames(file.path(output_dir, paste0(names(tables), ".csv")), names(tables))
  for (name in names(tables)) utils::write.csv(tables[[name]], paths[[name]], row.names = FALSE, na = "")
  invisible(c(tables, list(paths = paths)))
}
