# Saved/constructed method rows only. No RNG allocation, patients or bootstrap.
source("R/reporting/aim1_tables.R")

eq <- function(x, y) isTRUE(all.equal(x, y, check.attributes = FALSE, tolerance = 1e-11))
expect_error <- function(expr, message) {
  result <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(result, "error"), grepl(message, conditionMessage(result), fixed = TRUE))
}
tasks <- data.frame(
  task_id = paste0("t", 1:8), packet_id = paste0("packet-", 1:8), replicate_id = seq_len(8L),
  setting_id = c(rep("moderate", 4L), rep("shift", 2L), "high", "omit_x5"),
  scenario_id = c(rep("H1", 3L), "H0", "H1", "H1", "H0", "H1"),
  status = c("completed", "completed", "execution_error", "completed", "completed", "completed",
    "not_started", "completed"),
  lambda = c(rep(.50, 6L), .80, .50),
  baseline_profile = c(rep("stable", 4L), rep("mild_baseline_shift", 2L), "stable", "stable"),
  sensitivity = c(rep(NA_character_, 4L), rep("mild_baseline_shift", 2L), NA_character_, "omit_x5"),
  manuscript_commit = strrep("a", 40L), n_S = 70L, x = 42L, n_H = 300L, M = 120L,
  B = 100L, B_boot = 100L, alpha_star = .05, test_only = TRUE, M_source = "supplied_debug",
  calibration_status = "not_calibrated", validation_status = "not_performed")
methods <- c("support", "matching", "planning_only", "rct_only")
make_row <- function(i, method) {
  z <- tasks[i, setdiff(names(tasks), "status"), drop = FALSE]
  z$method <- method
  z$execution_status <- "completed"
  op <- method %in% c("support", "matching")
  rct <- method == "rct_only"
  z$planning_ess <- if (rct) NA_real_ else if (i == 1L) 10 else 12
  z$n_cc_plan <- if (rct) 120L else 50L
  z$ess_op <- if (!op) NA_real_ else if (i == 1L) 0 else 14
  z$final_ec_ess <- if (rct || i == 2L) NA_real_ else 20
  z$n_e_final <- 120L
  z$n_cc_final <- if (op && i == 1L) 60L else z$n_cc_plan
  z$checkpoint_index <- if (op) 90L else NA_integer_
  z$n_e_op <- if (op) 60L else NA_integer_
  z$n_cc_op <- if (op) 30L else NA_integer_
  z$overshoot_e <- if (op) 0L else NA_integer_
  z$overshoot_cc <- if (op) 5L else NA_integer_
  z$lock_index <- if (rct) NA_integer_ else if (op) z$checkpoint_index else z$n_e_final + z$n_cc_final
  z$n_e_lock <- if (rct) NA_integer_ else if (op) z$n_e_op else z$n_e_final
  z$n_cc_lock <- if (rct) NA_integer_ else if (op) z$n_cc_op else z$n_cc_final
  z$n_locked_ec <- if (rct) 0L else 30L
  z$true_ate <- if (z$scenario_id == "H0") 0 else if (i %in% 5:6) .14 else .15
  z$ate <- z$true_ate + if (i == 1L) .02 else -.04
  z$ci_available <- !(i == 2L && method == "matching")
  z$se <- if (z$ci_available) .03 else NA_real_
  z$ci_level <- .95
  z$ci_lower <- z$ate - stats::qnorm(.975) * z$se
  z$ci_upper <- z$ate + stats::qnorm(.975) * z$se
  z$phi2 <- as.integer(i == 1L)
  z$decision_known <- TRUE
  z$recruitment_evaluable <- TRUE
  z$analysis_status <- if (rct || i == 2L) "cc_only" else "hybrid"
  z
}
records <- do.call(rbind, c(lapply(c(1L, 2L, 4L), function(i)
  do.call(rbind, lapply(methods, function(method) make_row(i, method)))),
  lapply(5:6, function(i) do.call(rbind, lapply(c("support", "planning_only"), function(method) make_row(i, method)))),
  list(make_row(8L, "support"))))
summary <- summarize_aim1_tables(records, tasks)
cell <- function(table, method = "support", scenario = "H1", lambda = .50) {
  table[table$method == method & table$scenario_id == scenario & table$lambda == lambda, , drop = FALSE]
}
h1_support <- cell(summary$table3)
stopifnot(nrow(h1_support) == 1L, h1_support$test_only, h1_support$R_requested == 3L,
  h1_support$R_completed == 2L, h1_support$R_execution_failed == 1L,
  h1_support$n_planning_ess == 2L, eq(h1_support$mean_planning_ess, 11),
  eq(h1_support$sd_planning_ess, sqrt(2)), eq(h1_support$mean_initial_e_pct, 100 * 120 / 170))
h0_high <- cell(summary$table3, scenario = "H0", lambda = .80)
stopifnot(h0_high$R_pending == 1L, h0_high$R_completed == 0L, is.na(h0_high$mean_planning_ess))
ec <- cell(summary$table4)
stopifnot(ec$n_delta_ess == 2L, eq(ec$mean_delta_ess, -4),
  eq(ec$delta_ess_mae, 6), eq(ec$delta_ess_rmse, sqrt(52)),
  eq(ec$shortfall_pct, 50), eq(ec$mean_ess_op, 7), ec$n_final_ess == 1L,
  is.na(cell(summary$table4, method = "planning_only")$shortfall_pct))
recruitment <- cell(summary$table5)
stopifnot(eq(recruitment$mean_n_cc_final, 55), eq(recruitment$topup_pct, 50),
  eq(recruitment$mean_N2, 175), eq(recruitment$mean_saved_n, 65),
  eq(recruitment$saving_pct, 100 * 65 / 240), eq(recruitment$mean_remaining_cc, 25),
  eq(recruitment$mean_checkpoint_index, 90),
  eq(cell(summary$table5, "planning_only")$mean_lock_index, 170),
  is.na(cell(summary$table5, "planning_only")$mean_checkpoint_index),
  eq(cell(summary$table5, "rct_only")$mean_N2, 240),
  eq(cell(summary$table5, "rct_only")$saving_pct, 0))
inference <- cell(summary$table6)
stopifnot(inference$positive_n == 1L, inference$unresolved_n == 1L,
  is.na(inference$rejection_pct), is.na(inference$rejection_mcse_pp),
  eq(inference$rejection_lower_pct, 100 / 3), eq(inference$rejection_upper_pct, 200 / 3),
  inference$estimation_evaluable == 2L, eq(inference$ate_bias_pp, -1),
  eq(inference$ate_rmse_pp, sqrt(10)), inference$ci_level == .95, inference$valid_CI_n == 2L,
  eq(inference$CI_coverage_pct, 100), eq(inference$CI_availability, 2 / 3),
  cell(summary$table6, "matching")$valid_CI_n == 1L,
  cell(summary$table6, "matching")$unresolved_n == 1L)
shift <- cell(summary$table7)
stopifnot(nrow(shift) == 2L, eq(shift$ate_bias_pp, c(-1, -4)),
  identical(shift$baseline_profile, c("stable", "mild_baseline_shift")),
  identical(summary$sensitivity$sensitivity, "omit_x5"),
  summary$status$request_status[summary$status$table == "table7"] == "partially_requested",
  !any(summary$status$manuscript_budget_met))
high_only <- summarize_aim1_tables(records[FALSE, ], tasks[7L, ])
stopifnot(nrow(high_only$table7) == 0L,
  high_only$status$request_status[high_only$status$table == "table7"] == "not_requested",
  high_only$status$execution_status[high_only$status$table == "table3"] == "incomplete_execution")

stale <- records
stale$ci_level[1L] <- .90
expect_error(summarize_aim1_tables(stale, tasks), "verified 95% Wald intervals")
stale <- records
stale$ci_upper[1L] <- stale$ate[1L] + stats::qnorm(.95) * stale$se[1L]
expect_error(summarize_aim1_tables(stale, tasks), "verified 95% Wald intervals")
expect_error(summarize_aim1_tables(records[-1L, ], tasks), "one record for each requested method")
expect_error(summarize_aim1_tables(rbind(records, records[1L, ]), tasks), "one record for each requested method")
stale <- records
stale$n_e_final[1L] <- 119L
expect_error(summarize_aim1_tables(stale, tasks), "Enrollment is inconsistent")
stale <- records
stale$phi2[1L] <- NA_integer_
expect_error(summarize_aim1_tables(stale, tasks), "Known and unresolved")
stale <- tasks
stale$lambda[1L] <- .80
expect_error(summarize_aim1_tables(records, stale), "disagree on lambda")
stale_records <- records
stale_tasks <- tasks
stale_records$test_only <- stale_tasks$test_only <- FALSE
expect_error(summarize_aim1_tables(stale_records, stale_tasks), "passing frozen-rule provenance")
stale_records$B <- stale_tasks$B <- 1000L
stale_records$B_boot <- stale_tasks$B_boot <- 1000L
stale_records$M_source <- stale_tasks$M_source <- "validated_aim2"
stale_records$validation_status <- stale_tasks$validation_status <- "passing"
stale_records$calibration_status <- stale_tasks$calibration_status <- "calibrated"
for (field in c("frozen_design_id", "calibration_id", "validation_id", "rule_id")) {
  stale_records[[field]] <- stale_tasks[[field]] <- paste0("fixture-", field)
}
qualified <- summarize_aim1_tables(stale_records, stale_tasks)
stopifnot(!any(qualified$status$test_only), !any(qualified$status$manuscript_budget_met),
  any(qualified$table6$execution_status == "incomplete_execution"))

legacy_path <- "results/aim1_interface_debug/20261105_x41_M140_H1/stable_moderate__H1__00001/method_records.csv"
legacy <- utils::read.csv(legacy_path, stringsAsFactors = FALSE)
manifest <- unique(legacy[c("task_id", "packet_id", "setting_id", "scenario_id", "replicate_id")])
manifest$status <- "completed"
expect_error(summarize_aim1_tables(legacy, manifest), "verified 95% Wald intervals")

# The saved H0 and H1 method records can have different final-analysis branches
# even though they refer to the same realized conduct.
lock_tasks <- tasks[rep(1L, 8L), , drop = FALSE]
lock_tasks$task_id <- paste0("lock-t", seq_len(nrow(lock_tasks)))
lock_tasks$packet_id <- paste0("lock-packet-", seq_len(nrow(lock_tasks)))
lock_tasks$replicate_id <- rep(c(1L, 2L, 3L, 1L), each = 2L)
lock_tasks$conduct_id <- rep(paste0("conduct-", 1:4), each = 2L)
lock_tasks$sensitivity <- lock_tasks$setting_id <- c(rep("kappa_030", 6L), rep("kappa_070", 2L))
lock_tasks$scenario_id <- rep(c("H0", "H1"), times = 4L)
lock_tasks$status[c(4L, 5L, 6L)] <- c("not_started", "execution_error", "not_started")
observed_lock <- lock_tasks[lock_tasks$status == "completed", , drop = FALSE]
lock_records <- records[rep(1L, nrow(observed_lock)), , drop = FALSE]
lock_records[setdiff(names(observed_lock), "status")] <- observed_lock[setdiff(names(observed_lock), "status")]
lock_records$final_ec_ess <- c(20, NA_real_, 22, 19, 23)
lock_records$analysis_status[2L] <- "cc_only"
lock_records$ess_op[3L] <- 14
lock_records$n_cc_final[3L] <- 50L
lock_records$true_ate <- ifelse(lock_records$scenario_id == "H0", 0, .15)
lock_records$ate <- lock_records$true_ate + .01
lock_records$ci_lower <- lock_records$ate - stats::qnorm(.975) * lock_records$se
lock_records$ci_upper <- lock_records$ate + stats::qnorm(.975) * lock_records$se
lock_records$phi2 <- as.integer(lock_records$ate / lock_records$se > stats::qnorm(.95))

records$conduct_id <- tasks$conduct_id <- NA_character_
combined_records <- rbind(records, lock_records)
combined_tasks <- rbind(tasks, lock_tasks)
combined <- summarize_aim1_tables(combined_records, combined_tasks)
lock <- combined$lock_timing
stopifnot(nrow(lock) == 2L, identical(lock$kappa, c(.30, .70)),
  eq(lock$R_requested, c(3, 1)), eq(lock$R_completed, c(2, 1)),
  eq(lock$R_both_scenarios_completed, c(1, 1)), eq(lock$R_execution_failed, c(1, 0)),
  eq(lock$mean_delta_ess[1L], -3), eq(lock$delta_ess_mae[1L], 7),
  eq(lock$delta_ess_rmse[1L], sqrt(58)), eq(lock$shortfall_pct[1L], 50),
  eq(lock$mean_n_cc_final[1L], 55), eq(lock$topup_pct[1L], 50),
  eq(lock$saving_pct[1L], 100 * 65 / 240),
  eq(lock$mean_n_e_op[1L], 60), eq(lock$mean_n_cc_op[1L], 30),
  eq(lock$mean_overshoot_e[1L], 0), eq(lock$mean_overshoot_cc[1L], 5),
  eq(lock$mean_remaining_cc[1L], 25), eq(lock$mean_lock_index[1L], 90),
  eq(lock$n_final_ess_H0, c(2, 1)), eq(lock$n_final_ess_H1, c(0, 1)),
  eq(lock$mean_final_ess_H0, c(21, 19)), eq(lock$mean_final_ess_H1, c(NA, 23)))
for (name in paste0("table", 3:7)) stopifnot(eq(combined[[name]], summary[[name]]))
lock_inference <- combined$sensitivity[combined$sensitivity$sensitivity == "kappa_030", ]
stopifnot(identical(lock_inference$scenario_id, c("H0", "H1")),
  eq(lock_inference$R_requested, c(3, 3)), eq(lock_inference$R_completed, c(2, 1)),
  eq(lock_inference$mean_n_cc_final, c(55, 60)), eq(lock_inference$positive_n, c(0, 1)),
  all(is.na(lock_inference$mean_ess_op)))

changed <- lock_records
changed$ess_op[2L] <- 1
expect_error(summarize_aim1_tables(changed, lock_tasks), "disagree on shared conduct")
changed <- lock_records
changed$conduct_id[2L] <- "other"
expect_error(summarize_aim1_tables(changed, lock_tasks), "inconsistent Aim 1 shared conduct identity")
unpaired <- summarize_aim1_tables(lock_records[lock_records$scenario_id == "H0", ],
  lock_tasks[lock_tasks$scenario_id == "H0", ])
stopifnot(nrow(unpaired$lock_timing) == 0L,
  unpaired$status$request_status[unpaired$status$table == "lock_timing"] == "unpaired_input")
legacy_lock <- summarize_aim1_tables(lock_records[setdiff(names(lock_records), "conduct_id")],
  lock_tasks[setdiff(names(lock_tasks), "conduct_id")])
stopifnot(nrow(legacy_lock$lock_timing) == 0L, nrow(legacy_lock$sensitivity) == 4L,
  legacy_lock$status$request_status[legacy_lock$status$table == "lock_timing"] == "unpaired_input")

scratch <- tempfile("aim1-table-test-")
dir.create(scratch)
utils::write.csv(combined_records, file.path(scratch, "records.csv"), row.names = FALSE, na = "")
utils::write.csv(combined_tasks, file.path(scratch, "tasks.csv"), row.names = FALSE, na = "")
output <- file.path(scratch, "tables")
exported <- export_aim1_tables(file.path(scratch, "records.csv"), file.path(scratch, "tasks.csv"), output)
stopifnot(all(file.exists(exported$paths)), eq(exported$table6$ate_bias_pp, summary$table6$ate_bias_pp),
  eq(exported$lock_timing$R_requested, lock$R_requested))
expect_error(export_aim1_tables(records, tasks, output), "fresh output directory")
unlink(scratch, recursive = TRUE)
cat("PASS: Aim 1 tables, paired lock timing, scenario inference and CSV export. No simulation.\n")
