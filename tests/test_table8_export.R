# Deterministic report regression using saved trial records, without replay.
source("R/simulation/simulation_summary.R")
source("R/reporting/table8_export.R")

local({
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) stop("Supply at most one path to the historical trial_records.csv.")
  audit_csv <- if (length(args)) args[[1L]] else file.path(
    "results", "small_trial_delivery", "20261028_run01", "trial_records.csv")
  records <- read.csv(audit_csv, stringsAsFactors = FALSE, na.strings = c("", "NA"))
  stopifnot(nrow(records) == 10L, all(records$status == "completed"),
    all(records$test_only), all(records$validation_status == "not_performed"))

  root <- tempfile("table8-export-tests-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  near <- function(actual, expected) isTRUE(all.equal(actual, expected, tolerance = 1e-12))
  rejects <- function(expr, message) {
    error <- tryCatch({ force(expr); NULL }, error = identity)
    stopifnot(inherits(error, "error"), grepl(message, conditionMessage(error), fixed = TRUE))
  }

  complete <- export_table8(records, file.path(root, "complete"))
  tab <- complete$table[match(c("H0", "H1"), complete$table$scenario_id), ]
  pairs <- complete$pairs[match(records$task_id, complete$pairs$task_id), ]
  started <- records$stage2_started
  stopifnot(
    nrow(complete$table) == 2L, nrow(complete$pairs) == 10L,
    identical(tab$scenario_id, c("H0", "H1")),
    near(tab$stage1_positive_probability, c(0, 0)),
    near(tab$stage2_positive_probability, c(0, .8)),
    near(tab$positive_probability, c(0, .8)),
    near(tab$positive_mcse, c(0, sqrt(.8 * .2 / 5))),
    near(tab$expected_total_enrollment, c(104.8, 263)),
    near(tab$unresolved_probability, c(0, 0)),
    near(tab$mean_reduction_vs_rct, c(19.2, 85.0)),
    near(tab$enrollment_evaluable, c(5, 5)),
    all(tab$joint_validation_classification == "not_performed"),
    near(pairs$n_ref[started], rep(348, 6L)),
    near(pairs$n_ref[!started], rep(68, 4L)),
    near(pairs$n_new, records$n_new),
    near(pairs$reduction_vs_rct, c(0, 89, 96, 83, 0, 64, 0, 98, 0, 91)))

  complete_dir <- file.path(root, "complete")
  table_csv <- read.csv(file.path(complete_dir, "table8.csv"), stringsAsFactors = FALSE)
  pairs_csv <- read.csv(file.path(complete_dir, "table8_rct_pairs.csv"), stringsAsFactors = FALSE)
  stopifnot(near(table_csv$mean_reduction_vs_rct, complete$table$mean_reduction_vs_rct),
    near(pairs_csv$reduction_vs_rct, complete$pairs$reduction_vs_rct),
    all(table_csv$joint_validation_classification == "not_performed"))

  partial <- records
  incomplete <- which(partial$scenario_id == "H0" & partial$stage2_started)
  stopifnot(length(incomplete) == 1L)
  partial$status[incomplete] <- "failed"
  partial$path[incomplete] <- NA_character_
  partial$n_new[incomplete] <- 100L  # Counts accrued before the interruption.
  partial$phi2[incomplete] <- partial$phi_pos[incomplete] <-
    partial$stage2_positive[incomplete] <- NA_integer_
  partial$ci_available[incomplete] <- NA
  partial_result <- export_table8(partial, file.path(root, "partial"))
  partial_pair <- partial_result$pairs[
    partial_result$pairs$task_id == partial$task_id[incomplete], ]
  partial_h0 <- partial_result$table[partial_result$table$scenario_id == "H0", ]
  partial_h1 <- partial_result$table[partial_result$table$scenario_id == "H1", ]
  stopifnot(
    nrow(partial_pair) == 1L,
    is.na(partial_pair$n_ref), is.na(partial_pair$n_new), is.na(partial_pair$reduction_vs_rct),
    is.na(partial_h0$mean_reduction_vs_rct), partial_h0$enrollment_evaluable == 4L,
    is.na(partial_h0$expected_total_enrollment),
    is.na(partial_h0$positive_probability), is.na(partial_h0$positive_mcse),
    near(partial_h0$unresolved_probability, .2), near(partial_h0$positive_upper, .2),
    near(partial_h1$mean_reduction_vs_rct, 85.0), partial_h1$enrollment_evaluable == 5L,
    all(partial_result$table$joint_validation_classification == "not_performed"))

  stops <- records
  stop_rows <- which(stops$scenario_id == "H0" & !stops$stage2_started)[1:2]
  stops$path[stop_rows] <- c("stage1_futility", "stage1_early_positive")
  stops$M[stop_rows] <- NA_integer_
  stops$phi_pos[stop_rows] <- stops$stage1_positive[stop_rows] <- c(0L, 1L)
  stops_result <- export_table8(stops, file.path(root, "early_stops"))
  stopped_pairs <- stops_result$pairs[match(stops$task_id[stop_rows], stops_result$pairs$task_id), ]
  stopifnot(all(stopped_pairs$n_ref == 68L), all(stopped_pairs$reduction_vs_rct == 0L))

  # Synthetic inputs exercise the reporting contract without creating validation evidence.
  formal <- records
  formal$phase <- "validation"
  formal$test_only <- FALSE
  ids <- c("validation_id", "frozen_design_id", "calibration_id",
           "evidence_signature", "validation_plan_signature")
  classification <- list(mode = "formal_validation", test_only = FALSE,
    classification = "inconclusive", formal_validation_status = "inconclusive",
    execution_complete = TRUE,
    counts = list(H0 = list(r = 0L, u = 0L, R = 5L), H1 = list(r = 4L, u = 0L, R = 5L)))
  for (id in ids) {
    classification[[id]] <- paste0("synthetic-", id)
    formal[[id]] <- classification[[id]]
  }
  formal_result <- export_table8(formal, file.path(root, "synthetic_formal"), classification)
  stopifnot(all(formal_result$table$joint_validation_classification == "inconclusive"),
    near(formal_result$table$mean_reduction_vs_rct, c(19.2, 85.0)))
  for (label in c("passing", "failing")) {
    asserted <- classification
    asserted$classification <- asserted$formal_validation_status <- label
    rejects(export_table8(formal, file.path(root, paste0("asserted_", label)), asserted),
            "inconsistent with recomputed CP bounds")
  }
  incomplete_formal <- formal
  incomplete_formal$status[incomplete] <- "failed"
  incomplete_formal$phi_pos[incomplete] <- incomplete_formal$phi2[incomplete] <-
    incomplete_formal$stage2_positive[incomplete] <- NA_integer_
  incomplete_formal$ci_available[incomplete] <- NA
  incomplete_class <- classification
  incomplete_class$classification <- incomplete_class$formal_validation_status <- "incomplete_execution"
  incomplete_class$execution_complete <- FALSE
  incomplete_class$counts$H0$u <- 1L
  incomplete_result <- export_table8(incomplete_formal,
    file.path(root, "synthetic_incomplete"), incomplete_class)
  stopifnot(all(incomplete_result$table$joint_validation_classification == "incomplete_execution"),
    is.na(incomplete_result$table$positive_probability[1L]),
    near(incomplete_result$table$positive_upper[1L], .2))
  inconsistent_execution <- classification
  inconsistent_execution$classification <- inconsistent_execution$formal_validation_status <- "incomplete_execution"
  rejects(export_table8(formal, file.path(root, "asserted_incomplete"), inconsistent_execution),
          "inconsistent with recomputed CP bounds")
  ambiguous_execution <- incomplete_class
  ambiguous_execution$execution_complete <- NA
  rejects(export_table8(incomplete_formal, file.path(root, "missing_execution"), ambiguous_execution),
          "explicit execution-complete flag")
  # More constructed rows exercise both completed branches, not new trials.
  synthetic <- formal[rep(match(c("H0", "H1"), formal$scenario_id), each = 100L), ]
  synthetic$task_id <- paste0("synthetic_count_only_", seq_len(nrow(synthetic)))
  synthetic$path <- "stage1_futility"
  synthetic$stage2_started <- FALSE
  synthetic$phi2 <- NA_integer_
  synthetic$phi_pos <- synthetic$stage1_positive <- c(rep(0L, 100L), rep(1L, 95L), rep(0L, 5L))
  synthetic$path[synthetic$phi_pos == 1L] <- "stage1_early_positive"
  synthetic$stage2_positive <- 0L
  synthetic$n_e <- synthetic$n_cc <- synthetic$n_cc_final <- 0L
  synthetic$n_locked_ec <- 0L
  synthetic$n_new <- synthetic$n_s
  synthetic$M <- NA_integer_
  synthetic$ci_available <- FALSE
  genuine_class <- classification
  genuine_class$classification <- genuine_class$formal_validation_status <- "passing"
  genuine_class$counts <- list(H0 = list(r = 0L, u = 0L, R = 100L),
                              H1 = list(r = 95L, u = 0L, R = 100L))
  passing_result <- export_table8(synthetic, file.path(root, "synthetic_passing"), genuine_class)
  stopifnot(all(passing_result$table$joint_validation_classification == "passing"))
  synthetic$phi_pos[1:20] <- synthetic$stage1_positive[1:20] <- 1L
  synthetic$path[1:20] <- "stage1_early_positive"
  genuine_class$classification <- genuine_class$formal_validation_status <- "failing"
  genuine_class$counts$H0$r <- 20L
  failing_result <- export_table8(synthetic, file.path(root, "synthetic_failing"), genuine_class)
  stopifnot(all(failing_result$table$joint_validation_classification == "failing"))
  rejects(export_table8(records, file.path(root, "bad_workflow"), classification),
          "Test-only records")
  wrong_id <- classification
  wrong_id$validation_id <- "another-validation"
  rejects(export_table8(formal, file.path(root, "bad_id"), wrong_id),
          "disagree on validation_id")
  wrong_count <- classification
  wrong_count$counts$H1$r <- 3L
  rejects(export_table8(formal, file.path(root, "bad_count"), wrong_count),
          "different decision counts")
  inconsistent <- records
  inconsistent$n_cc_final[incomplete] <- inconsistent$n_cc_final[incomplete] + 1L
  rejects(export_table8(inconsistent, file.path(root, "bad_enrollment")),
          "Completed enrollment does not match")
  rejects(export_table8(records, complete_dir), "fresh output directory")

  cat("Table 8 checks passed: 10 historical records, incomplete enrollment, early stops, independent CP classification recheck, asserted-label rejection and synthetic pass/fail/inconclusive/incomplete paths; zero new trials.\n")
})
