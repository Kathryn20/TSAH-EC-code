# Read-only summaries for pilot records AND separate, provenance-checked Aim 1 data.
# Source after R/load_aim1.R and development/pilots/lock_timing.R.
lt_keys <- c("forecast_ESS", "planned_CC", "E_at_lock", "CC_at_lock",
  "operational_ESS", "final_CC", "topup_rate", "topup_size",
  "remaining_E", "remaining_CC", "post_CC_fraction", "P_CC_gt_E", "P_CC_gt_2E",
  "mean_I", "P_I_below_M", "mean_shortfall", "P_I_below_90pct_M", "planonly_I",
  "planonly_P_I_below_M", "planonly_P_I_below_90pct_M", "planonly_mean_shortfall",
  "change_in_shortfall_risk", "change_in_mean_gap", "change_in_severe_risk",
  "shortfall_avoided", "shortfall_introduced")

lt_moments <- function(x, keys) {
  vals <- x[keys]
  mu <- vapply(vals, function(z) if (all(is.na(z))) NA_real_ else mean(z, na.rm = TRUE), numeric(1))
  se <- vapply(vals, function(z) {
    n <- sum(!is.na(z))
    if (n < 2) NA_real_ else sd(z, na.rm = TRUE) / sqrt(n)
  }, numeric(1))
  data.frame(replicates = nrow(x), n_with_remaining = sum(!is.na(x$post_CC_fraction)),
    as.list(mu), as.list(setNames(se, paste0("mcse_", names(se)))), check.names = FALSE)
}

# Recompute the integer-denominator metrics; require the full factorial and common plans.
lt_check <- function(x, n, M = 155L) {
  prototype_count(n, "replicates", 2L)
  stopifnot(nrow(x) == 12 * n, all(x$replicate_id %in% seq_len(n)),
    all(x$kappa %in% c(.3, .5, .7)), all(x$shift_SD %in% c(0, .4, 1, 2)),
    !anyDuplicated(x[c("replicate_id", "kappa", "shift_SD")]))
  recalc <- lt_metrics(M, x$planned_CC, x$E_at_lock, x$CC_at_lock, x$final_CC, x$final_ESS)
  for (key in names(recalc)) {
    if (!isTRUE(all.equal(recalc[[key]], x[[key]], tolerance = 1e-10)))
      stop("Inconsistent trial metric: ", key)
  }
  same <- function(cols) {
    groups <- x[!duplicated(x[cols]), , drop = FALSE]
    g <- do.call(paste, x[cols])
    reference <- match(g, do.call(paste, groups[cols]))
    function(keys) all(vapply(keys, function(k) identical(x[[k]], groups[[k]][reference]), logical(1)))
  }
  stopifnot(same("replicate_id")(c("planned_CC", "forecast_ESS")),
    same(c("replicate_id", "shift_SD"))(c("planonly_I", "planonly_mean_shortfall",
      "planonly_P_I_below_M", "planonly_P_I_below_90pct_M")),
    same(c("replicate_id", "kappa"))(c("E_at_lock", "CC_at_lock")),
    all(x$threshold_E == ceiling(M * x$kappa)),
    all(x$threshold_CC == ceiling(x$planned_CC * x$kappa)),
    all(x$E_at_lock >= x$threshold_E & x$CC_at_lock >= x$threshold_CC),
    all(x$E_at_lock == x$threshold_E | x$CC_at_lock == x$threshold_CC),
    all(x$final_ESS <= x$n_locked + 1e-8),
    all(x$planonly_I >= x$planned_CC),
    all(x$planonly_P_I_below_M == (x$planonly_I < M)),
    all(x$planonly_P_I_below_90pct_M == (x$planonly_I < .9 * M)),
    max(abs(x$planonly_mean_shortfall - pmax(M - x$planonly_I, 0))) < 1e-8)
  invisible(TRUE)
}

lt_summarize <- function(x, n) {
  lt_check(x, n)
  x$change_in_shortfall_risk <- x$P_I_below_M - x$planonly_P_I_below_M
  x$change_in_mean_gap <- x$mean_shortfall - x$planonly_mean_shortfall
  x$change_in_severe_risk <- x$P_I_below_90pct_M - x$planonly_P_I_below_90pct_M
  x$shortfall_avoided <- as.integer(x$change_in_shortfall_risk == -1)
  x$shortfall_introduced <- as.integer(x$change_in_shortfall_risk == 1)
  rows <- contrasts <- list()
  for (s in c(0, .4, 1, 2)) {
    cells <- list()
    for (k in c(.3, .5, .7)) {
      a <- x[x$shift_SD == s & x$kappa == k, ]
      cells[[as.character(k)]] <- a[order(a$replicate_id), ]
      rows[[length(rows) + 1L]] <- data.frame(kappa = k, shift_SD = s, lt_moments(a, lt_keys))
    }
    for (pair in list(c("0.3","0.5"), c("0.5","0.7"), c("0.3","0.7"))) {
      early <- cells[[pair[1]]]
      late <- cells[[pair[2]]]
      stopifnot(identical(early$replicate_id, late$replicate_id))
      d <- late[lt_keys] - early[lt_keys]
      contrasts[[length(contrasts) + 1L]] <- data.frame(
        kappa_difference = paste(pair[2], pair[1], sep = "-"), shift_SD = s,
        lt_moments(d, lt_keys))
    }
  }
  list(landmarks = do.call(rbind, rows), paired_contrasts = do.call(rbind, contrasts))
}

# Distinct simulation seeds and implementations. Descriptive combined MCSE only.
lt_compare <- function(est, reference, key = "kappa") {
  ref <- read.csv(reference, stringsAsFactors = FALSE)
  id <- function(z) paste(z[[key]], z$shift_SD)
  stopifnot(nrow(est) == 12L, nrow(ref) == 12L, !anyDuplicated(id(est)),
    setequal(id(est), id(ref)), all(ref$replicates > 1))
  ref <- ref[match(id(est), id(ref)), ]
  measures <- intersect(lt_keys, names(ref))
  stopifnot(all(c("final_CC", "P_CC_gt_E", "P_CC_gt_2E", "P_I_below_M") %in% measures),
    all(paste0("mcse_", measures) %in% names(ref)))
  do.call(rbind, lapply(measures, function(m) {
    se <- paste0("mcse_", m)
    d <- est[[m]] - ref[[m]]
    combined <- sqrt(est[[se]]^2 + ref[[se]]^2)
    data.frame(est[c(key, "shift_SD")], metric = m, R_n = est$replicates,
      Python_n = ref$replicates, R_est = est[[m]], Python_est = ref[[m]],
      R_mcse = est[[se]], Python_mcse = ref[[se]], difference = d,
      combined_mcse = combined, standardized = ifelse(combined > 0, d / combined, NA_real_))
  }))
}

# Read-only audit of one student run. Identify the H1 conduct only, not two
# independent observations per shared H0/H1 conduct. Never mix final-branch
# credit with the pilot's pre-outcome ESS.
lt_saved <- function(folder, setting = "primary", allow_fixture = FALSE) {
  options_k <- c(primary = .5, kappa_030 = .3, kappa_070 = .7, mild_baseline_shift = .5)
  stopifnot(length(setting) == 1L, setting %in% names(options_k))
  read <- function(name) .aim1_table_read(file.path(folder, paste0(name, ".csv")), name)
  records <- read("method_records")
  tasks <- read("task_status")
  a <- .aim1_table_requested(records, tasks)
  flag <- a$test_only[[1L]]
  if (flag && !isTRUE(allow_fixture)) stop("Debug/test-only records cannot provide formal evidence.")
  z <- a[a$scenario_id == "H1" & a$lambda == .5 & a$method == "support", ]
  kind <- ifelse(is.na(z$sensitivity), "primary", z$sensitivity)
  if (!nrow(z) || !all(kind == setting) || any(z$status != "completed") ||
      anyDuplicated(z$task_id) || anyDuplicated(z$replicate_id) ||
      !all(z$recruitment_evaluable) || any(z$M != 155L) || any(z$n_cc_plan < 16L) ||
      (!flag && (nrow(z) != 2000L || !setequal(z$replicate_id, 1:2000)))) {
    stop("Expected a complete single-setting moderate H1 roster (formal N=2000, M=155).")
  }
  records <- records[records$method == "support", ]
  raw <- records[match(z$packet_id, records$packet_id), ]
  required <- c("threshold_e", "threshold_cc", "n_cc_target_final", "remaining_cc_at_lock",
    "final_cc_only", "final_fallback_used", "final_ec_ess_status", "data_or_software_error",
    "unresolved", "plan_id")
  stopifnot(all(required %in% names(raw)), !anyNA(raw[required]), length(unique(raw$plan_id)) == 1L,
    is.logical(raw$final_cc_only), is.logical(raw$final_fallback_used),
    !any(raw$data_or_software_error), !any(raw$unresolved), all(z$decision_known))
  k <- options_k[[setting]]
  cc_only <- raw$final_cc_only
  stopifnot(all(raw$threshold_e == ceiling(k * z$M)), all(raw$threshold_cc == ceiling(k * z$n_cc_plan)),
    all(z$n_e_op >= raw$threshold_e & z$n_cc_op >= raw$threshold_cc),
    all(z$n_e_op == raw$threshold_e | z$n_cc_op == raw$threshold_cc),
    all(z$n_e_op + z$n_cc_op == z$checkpoint_index),
    all(raw$n_cc_target_final == z$n_cc_final),
    all(raw$remaining_cc_at_lock == z$n_cc_final - z$n_cc_op),
    all(cc_only == raw$final_fallback_used), all(is.na(z$final_ec_ess[cc_only])),
    all(raw$final_ec_ess_status == ifelse(cc_only, "not_used_cc_only", "used_hybrid")))
  credit <- ifelse(cc_only, 0, z$final_ec_ess)
  stopifnot(all(credit[!cc_only] > 0), all(credit <= z$n_locked_ec + 1e-7))
  v <- lt_metrics(z$M, z$n_cc_plan, z$n_e_op, z$n_cc_op, z$n_cc_final, credit)
  v$fallback_rate <- as.integer(cc_only)
  data.frame(test_only = flag, plan_id = raw$plan_id[1], setting = setting, kappa = k,
    basis = "recorded_final_analysis_branch", lt_moments(v, names(v)))
}
