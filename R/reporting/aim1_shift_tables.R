# Saved-record reporting for the additional .25/.50 Stage 2 X5 shifts.
# The original zero/.10 results are reused; no trial or RNG is executed here.

.x5_report_read <- function(x, label) {
  if (is.character(x) && length(x) == 1L && file.exists(x)) {
    x <- utils::read.csv(x, stringsAsFactors = FALSE, na.strings = c("", "NA"))
  }
  if (!is.data.frame(x) || anyDuplicated(names(x))) stop(label, " must be a data frame or CSV.")
  for (field in intersect(c("packet_id", "task_id", "setting_id", "scenario_id", "conduct_id",
      "sensitivity", "baseline_profile", "method", "manuscript_commit", "calibration_id",
      "validation_id", "frozen_design_id", "rule_id"), names(x))) x[[field]] <- as.character(x[[field]])
  x
}

# Extend only the two setting-category checks in the unchanged table validator.
# Validation is performed separately for each shift, preserving its own truth.
.x5_report_validator <- function() {
  ns <- asNamespace("tsahec")
  fun <- get(".aim1_table_requested", ns)
  hits <- c(sensitivity = 0L, shift = 0L)
  keys <- c("x5_shift_025", "x5_shift_050")
  walk <- function(node) {
    if (!is.call(node)) return(node)
    if (identical(node[[1L]], as.name("<-")) && length(node) == 3L &&
        identical(node[[2L]], as.name("sensitivity"))) {
      original <- eval(node[[3L]], baseenv())
      required <- c("kappa_030", "kappa_070", "no_truncation", "omit_x5",
        "historical_minus_020", "historical_plus_020", "rho_min_025", "mild_baseline_shift")
      if (!identical(original, required)) stop("Accepted reporting sensitivity categories changed.")
      node[[3L]] <- as.call(c(list(as.name("c")), as.list(c(original, keys))))
      hits[["sensitivity"]] <<- hits[["sensitivity"]] + 1L
    }
    if (identical(node[[1L]], as.name("<-")) && length(node) == 3L &&
        identical(node[[2L]], as.name("shift"))) {
      if (!identical(node[[3L]], quote(tasks$sensitivity %in% "mild_baseline_shift"))) {
        stop("Accepted reporting shift category changed.")
      }
      node[[3L]] <- quote(tasks$sensitivity %in% c("mild_baseline_shift", "x5_shift_025", "x5_shift_050"))
      hits[["shift"]] <<- hits[["shift"]] + 1L
    }
    if (length(node) > 1L) for (i in 2:length(node)) node[[i]] <- walk(node[[i]])
    node
  }
  body(fun) <- walk(body(fun))
  if (!identical(unname(hits), c(1L, 1L))) stop("Cannot identify the two accepted reporting category checks.")
  fun
}

.x5_report_truth <- function(delta, scenario) {
  ns <- asNamespace("tsahec")
  truth <- ns$calibrate_prototype_truth(list(scenario = scenario, p0 = .45, p1 = .60,
    beta_X = c(.02, .12, -.15, -.02, .28, -.08)))
  shift <- truth$beta_X[[5L]] * delta
  pc <- ns$prototype_trial_marginal_risk(truth$beta0 + shift, truth$beta_X)
  pe <- ns$prototype_trial_marginal_risk(truth$beta0 + truth$betaT + shift, truth$beta_X)
  c(true_p_c = pc, true_p_e = pe, true_ate = pe - pc)
}

.x5_report_combine <- function(x) {
  columns <- unique(unlist(lapply(x, names), use.names = FALSE))
  x <- lapply(x, function(z) {
    for (k in setdiff(columns, names(z))) z[[k]] <- NA
    z[columns]
  })
  out <- do.call(rbind, x); rownames(out) <- NULL; out
}

.x5_report_attach <- function(data, records) {
  key <- function(z) paste(z$packet_id, z$method, sep = "\r")
  index <- match(key(data), key(records))
  if (anyNA(index)) stop("A completed requested method is missing from its saved rows.")
  for (field in setdiff(names(records), names(data))) data[[field]] <- records[[field]][index]
  data
}

# New and reused inputs retain their original source/version/qualification IDs.
summarize_aim1_shift_tables <- function(new_method_records, new_task_status,
    existing_method_records, existing_task_status, expected_R = 2000L) {
  nr <- .x5_report_read(new_method_records, "new_method_records")
  nt <- .x5_report_read(new_task_status, "new_task_status")
  er <- .x5_report_read(existing_method_records, "existing_method_records")
  et <- .x5_report_read(existing_task_status, "existing_task_status")
  if (length(expected_R) != 1L || !is.numeric(expected_R) || !is.finite(expected_R) ||
      expected_R < 2L || expected_R != floor(expected_R)) stop("Declare the fixed repetition count.")
  if (expected_R != 2000L && (!all(nt$test_only %in% TRUE) || !all(et$test_only %in% TRUE))) {
    stop("Formal additional-shift reports require R=2000 per shift and scenario.")
  }
  ns <- asNamespace("tsahec")
  # Validate the entire original export before selecting the two reusable levels.
  old <- .x5_report_attach(ns$.aim1_table_requested(er, et), er)
  if (any(et$status != "completed") || any(nt$status != "completed")) {
    stop("Incomplete execution: retain missing packets rather than adding replacements.")
  }
  if (!setequal(unique(nt$sensitivity), c("x5_shift_025", "x5_shift_050")) ||
      any(nt$setting_id != nt$sensitivity) || any(!nr$method %in% c("support", "planning_only"))) {
    stop("The new export must contain exactly the two new two-method shift settings.")
  }
  wanted <- paste(rep(nt$packet_id, each = 2L), rep(c("support", "planning_only"), nrow(nt)), sep = "\r")
  actual <- paste(nr$packet_id, nr$method, sep = "\r")
  if (anyNA(nt$packet_id) || anyDuplicated(nt$packet_id) || anyDuplicated(nt$task_id) ||
      anyDuplicated(actual) || !setequal(actual, wanted) || nrow(nr) != 2L * nrow(nt)) {
    stop("New method rows must exactly match all requested paired packets; foreign rows are not discarded.")
  }
  fixed <- c(n_S = 70, x = 42, M = 155, n_H = 300, B = 1000, B_boot = 1000,
    alpha_star = .05, lambda = .50)
  for (k in names(fixed)) if (!k %in% names(nt) || anyNA(nt[[k]]) || any(nt[[k]] != fixed[[k]])) {
    stop("Unexpected new fixed input: ", k)
  }
  for (k in c("manuscript_commit", "M_source", "test_only", "calibration_status",
      "validation_status", "calibration_id", "validation_id", "frozen_design_id", "rule_id")) {
    if (!k %in% names(nt) || !k %in% names(et) || length(unique(nt[[k]])) != 1L ||
        !identical(unique(nt[[k]]), unique(et[[k]]))) stop("New/reused provenance differs: ", k)
  }
  if (length(intersect(nt$packet_id, et$packet_id))) stop("New and reused packet identities overlap.")
  validator <- .x5_report_validator()
  levels <- list(
    list(delta = 0, data = old[old$lambda == .5 & is.na(old$sensitivity), ], origin = "reused_primary"),
    list(delta = .10, data = old[old$sensitivity %in% "mild_baseline_shift", ], origin = "reused_primary"))
  for (key in c("x5_shift_025", "x5_shift_050")) {
    t <- nt[nt$sensitivity == key, , drop = FALSE]
    r <- nr[nr$packet_id %in% t$packet_id, , drop = FALSE]
    levels[[length(levels) + 1L]] <- list(delta = c(x5_shift_025 = .25, x5_shift_050 = .50)[[key]],
      data = .x5_report_attach(validator(r, t), r), origin = "new_additional_shift")
  }
  comparison <- forecast <- paired <- statuses <- reused <- list()
  for (level in levels) {
    delta <- level$delta
    data <- level$data[level$data$method %in% c("support", "planning_only"), , drop = FALSE]
    counts <- table(factor(data$scenario_id, c("H0", "H1")), factor(data$method, c("support", "planning_only")))
    if (any(counts != expected_R) || nrow(data) != 4L * expected_R) {
      stop("Each mean shift requires exactly R rows for each scenario and method.")
    }
    # Verify paired recruitment starts from the same forecast and initial target.
    for (scenario in c("H0", "H1")) {
      d <- data[data$scenario_id == scenario, , drop = FALSE]
      a <- d[d$method == "support", ]; b <- d[d$method == "planning_only", ]
      b <- b[match(a$packet_id, b$packet_id), , drop = FALSE]
      if (anyNA(b$packet_id) || anyDuplicated(a$packet_id) ||
          !identical(a$task_id, b$task_id) || !identical(a$n_cc_plan, b$n_cc_plan) ||
          !isTRUE(all.equal(a$planning_ess, b$planning_ess, tolerance = 0, check.attributes = FALSE))) {
        stop("Support/Planning-only rows are not paired on the shared packet and forecast.")
      }
      truth <- .x5_report_truth(delta, scenario)
      for (field in names(truth)) {
        if (!field %in% names(d) || anyNA(d[[field]]) ||
            any(!is.finite(d[[field]])) || any(abs(d[[field]] - truth[[field]]) > 1e-10)) {
          stop("Stored ", field, " does not match the declared shifted Stage 2 population.")
        }
      }
      for (method in c("support", "planning_only")) {
        g <- d[d$method == method, , drop = FALSE]
        cell <- ns$.aim1_table_cell(g)
        if (length(unique(g$setting_id)) != 1L) stop("A mean-shift cell contains multiple setting identities.")
        cell$setting_id <- unique(g$setting_id)
        cell$x5_stage2_mean <- delta; cell$x5_shift_sd <- delta / .25
        cell$result_origin <- level$origin
        cell$scope <- "fixed_input_Stage2_sensitivity"
        cell$true_ate <- truth[["true_ate"]]
        cell$true_p_c <- truth[["true_p_c"]]; cell$true_p_e <- truth[["true_p_e"]]
        cell$final_cc_only_n <- sum(g$final_cc_only %in% TRUE)
        cell$final_fallback_n <- sum(g$final_fallback_used %in% TRUE)
        cell$mc_lower_pct <- 100 * stats::binom.test(cell$positive_n, expected_R)$conf.int[[1L]]
        cell$mc_upper_pct <- 100 * stats::binom.test(cell$positive_n + cell$unresolved_n, expected_R)$conf.int[[2L]]
        if (cell$unresolved_n > 0L) cell$rejection_mcse_pp <- cell$rejection_pct <- NA_real_
        comparison[[length(comparison) + 1L]] <- cell
        delta_ess <- g$ess_op - g$planning_ess
        known <- is.finite(delta_ess)
        average <- function(x) if (any(is.finite(x))) mean(x[is.finite(x)]) else NA_real_
        forecast[[length(forecast) + 1L]] <- data.frame(
          x5_stage2_mean = delta, x5_shift_sd = delta / .25, scenario_id = scenario, method = method,
          R_requested = expected_R, planning_ESS_valid_n = sum(is.finite(g$planning_ess)),
          operational_ESS_valid_n = sum(is.finite(g$ess_op)), paired_ESS_n = sum(known),
          planning_zero_n = sum(g$planning_ess == 0, na.rm = TRUE),
          operational_zero_n = if (method == "support") sum(g$ess_op == 0, na.rm = TRUE) else NA_integer_,
          mean_planning_ess = average(g$planning_ess), mean_operational_ess = average(g$ess_op),
          mean_ESS_delta = average(delta_ess), MAE = average(abs(delta_ess)),
          RMSE = if (any(known)) sqrt(mean(delta_ess[known]^2)) else NA_real_,
          shortfall_n = if (any(known)) sum(delta_ess[known] < 0) else NA_integer_,
          shortfall_pct = if (any(known)) 100 * mean(delta_ess[known] < 0) else NA_real_,
          lock_ESS_valid_n = sum(is.finite(g$ess_lock)), mean_lock_ess = average(g$ess_lock),
          final_ESS_valid_n = sum(is.finite(g$final_ec_ess)), mean_final_ess = average(g$final_ec_ess),
          result_origin = level$origin, test_only = cell$test_only)
        if (level$origin == "reused_primary") reused[[length(reused) + 1L]] <- cell[c(
          "x5_stage2_mean", "scenario_id", "method", "R_requested", "R_completed",
          "setting_id", "sensitivity", "manuscript_commit", "calibration_id", "validation_id",
          "frozen_design_id", "rule_id", "test_only", "result_origin")]
      }
      finite_summary <- function(x) {
        x <- x[is.finite(x)]
        c(n = length(x), mean = if (length(x)) mean(x) else NA_real_,
          mcse = if (length(x) > 1L) stats::sd(x) / sqrt(length(x)) else NA_real_)
      }
      error_a <- 100 * (a$ate - a$true_ate); error_b <- 100 * (b$ate - b$true_ate)
      values <- list(ate_diff_pp = 100 * (a$ate - b$ate),
        abs_error_diff_pp = abs(error_a) - abs(error_b),
        squared_error_diff_pp2 = error_a^2 - error_b^2,
        n_cc_diff = a$n_cc_final - b$n_cc_final,
        lock_index_diff = a$lock_index - b$lock_index,
        final_ess_diff = a$final_ec_ess - b$final_ec_ess,
        rejection_diff_pp = ifelse(a$decision_known & b$decision_known, 100 * (a$phi2 - b$phi2), NA_real_),
        coverage_diff_pp = ifelse(a$ci_available & b$ci_available,
          100 * ((a$ci_lower <= a$true_ate & a$true_ate <= a$ci_upper) -
            (b$ci_lower <= b$true_ate & b$true_ate <= b$ci_upper)), NA_real_))
      metrics <- lapply(values, finite_summary)
      measures <- setNames(unlist(metrics, use.names = FALSE),
        unlist(lapply(names(values), function(k) paste(c("n", "mean", "mcse"), k, sep = "_"))))
      if (measures[["n_rejection_diff_pp"]] != expected_R) {
        measures[c("mean_rejection_diff_pp", "mcse_rejection_diff_pp")] <- NA_real_
      }
      paired[[length(paired) + 1L]] <- as.data.frame(c(list(
        x5_stage2_mean = delta, x5_shift_sd = delta / .25, scenario_id = scenario,
        comparison = "Support_minus_Planning_only", paired_packets = nrow(a),
        result_origin = level$origin, test_only = unique(a$test_only)), as.list(measures)),
        stringsAsFactors = FALSE)
    }
    statuses[[length(statuses) + 1L]] <- data.frame(x5_stage2_mean = delta,
      result_origin = level$origin, requested_packets = 2L * expected_R,
      requested_method_analyses = 4L * expected_R, completed_method_analyses = nrow(data),
      execution_status = "complete", fixed_budget_met = expected_R == 2000L,
      test_only = unique(data$test_only))
  }
  out <- lapply(list(comparison = comparison, forecast = forecast, paired = paired,
    status = statuses, reuse = reused), .x5_report_combine)
  for (k in names(out)) {
    z <- out[[k]]
    order_fields <- intersect(c("x5_stage2_mean", "scenario_id", "method"), names(z))
    z <- z[do.call(order, unname(z[order_fields])), , drop = FALSE]
    rownames(z) <- NULL; out[[k]] <- z
  }
  if (nrow(out$comparison) != 16L || nrow(out$forecast) != 16L || nrow(out$paired) != 8L ||
      nrow(out$status) != 4L || nrow(out$reuse) != 8L) stop("Four-level report coverage changed.")
  out
}
