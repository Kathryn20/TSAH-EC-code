# Typed saved-row arithmetic fixtures only: no patients, RNG, trial or bootstrap.
stopifnot(requireNamespace("tsahec", quietly = TRUE))
source("R/reporting/aim1_shift_tables.R")
fixture <- new.env(parent = baseenv())
sys.source("tests/supplementary/fixtures_controller.R", envir = fixture)
base <- fixture$supplementary_controller_fixture$rows
before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
namespace_before <- body(get(".aim1_table_requested", asNamespace("tsahec")))
checks <- character()
check <- function(name, condition) {
  stopifnot(isTRUE(condition)); checks <<- c(checks, name); cat("PASS:", name, "\n")
}
reject <- function(code) !is.null(tryCatch({ force(code); NULL }, error = identity))
make_level <- function(delta, setting, sensitivity, methods) {
  tasks <- rows <- list()
  for (scenario in c("H0", "H1")) for (i in 1:2) {
    source <- base[base$scenario_id == scenario, , drop = FALSE]
    source$packet_id <- paste0("metadata_", setting, "_", scenario, "_", i)
    source$task_id <- paste0("task_", source$packet_id)
    source$setting_id <- setting; source$replicate_id <- i
    source$sensitivity <- sensitivity
    source$baseline_profile <- if (delta == 0) "stable" else "mild_baseline_shift"
    source$plan_id <- paste0("metadata_plan_", setting)
    source$test_only <- TRUE; source$M_source <- "supplied_debug"
    source$calibration_status <- "not_calibrated"; source$validation_status <- "not_performed"
    for (k in c("calibration_id", "validation_id", "frozen_design_id", "rule_id")) source[[k]] <- NA_character_
    source$conduct_id <- NA_character_
    source$true_ate <- .x5_report_truth(delta, scenario)[["true_ate"]]
    source$true_p_c <- .x5_report_truth(delta, scenario)[["true_p_c"]]
    source$true_p_e <- .x5_report_truth(delta, scenario)[["true_p_e"]]
    for (method in methods) {
      row <- source; row$method <- method
      row$ate <- row$true_ate + if (method == "support") c(-.01, .03)[i] else c(-.02, .04)[i]
      row$estimation_error <- row$ate - row$true_ate
      row$ci_lower <- row$ate - qnorm(.975) * row$se
      row$ci_upper <- row$ate + qnorm(.975) * row$se
      row$ci90_lower <- row$ate - qnorm(.95) * row$se
      row$ci90_upper <- row$ate + qnorm(.95) * row$se
      row$phi2 <- as.integer(i == 2L); row$decision_known <- TRUE
      if (method == "planning_only") {
        row$n_cc_final <- row$n_cc_plan
        row$checkpoint_index <- row$n_e_op <- row$n_cc_op <- NA_integer_
        row$ess_op <- NA_real_; row$lock_index <- row$M + row$n_cc_final
      }
      if (method == "rct_only") {
        row$n_cc_plan <- row$n_cc_final <- row$M
        row$planning_ess <- row$ess_op <- row$final_ec_ess <- NA_real_
        row$final_cc_only <- TRUE; row$analysis_branch <- row$analysis_status <- "cc_only"
      }
      rows[[length(rows) + 1L]] <- row
    }
    task <- source[c("packet_id", "task_id", "setting_id", "scenario_id", "replicate_id", "conduct_id",
      "lambda", "baseline_profile", "sensitivity", "n_S", "x", "M", "n_H", "B", "B_boot",
      "alpha_star", "manuscript_commit", "M_source", "test_only", "calibration_status",
      "validation_status", "calibration_id", "validation_id", "frozen_design_id", "rule_id")]
    task$status <- "completed"; task$expected_methods <- paste(methods, collapse = "|")
    tasks[[length(tasks) + 1L]] <- task
  }
  list(records = do.call(rbind, rows), tasks = do.call(rbind, tasks))
}
zero <- make_level(0, "moderate", NA_character_, c("support", "matching", "planning_only", "rct_only"))
mild <- make_level(.1, "mild_baseline_shift", "mild_baseline_shift", c("support", "planning_only"))
a <- make_level(.25, "x5_shift_025", "x5_shift_025", c("support", "planning_only"))
b <- make_level(.5, "x5_shift_050", "x5_shift_050", c("support", "planning_only"))
oldr <- rbind(zero$records, mild$records); oldt <- rbind(zero$tasks, mild$tasks)
newr <- rbind(a$records, b$records); newt <- rbind(a$tasks, b$tasks)
result <- summarize_aim1_shift_tables(newr, newt, oldr, oldt, expected_R = 2L)
check("four levels, 16 comparison cells and eight paired differences", nrow(result$comparison) == 16L && nrow(result$paired) == 8L)
check("all results retain explicit test-only status", all(result$comparison$test_only) && all(result$paired$test_only))
check("original zero/.10 rows are reused rather than regenerated", nrow(result$reuse) == 8L && all(result$reuse$result_origin == "reused_primary"))
check("shift-specific true ATE remains zero at H0", all(result$comparison$true_ate[result$comparison$scenario_id == "H0"] == 0))
check("H1 truth changes by the declared shifted population", length(unique(result$comparison$true_ate[result$comparison$scenario_id == "H1"])) == 4L)
support <- result$comparison[result$comparison$method == "support", ]
check("ATE bias is against truth in percentage points", all(abs(support$ate_bias_pp - 1) < 1e-10))
check("ATE RMSE uses all available estimates", all(abs(support$ate_rmse_pp - sqrt(5)) < 1e-10))
check("paired ATE difference uses matched packets", all(abs(result$paired$mean_ate_diff_pp) < 1e-10))
check("Planning-only operational ESS remains inapplicable", all(is.na(result$forecast$MAE[result$forecast$method == "planning_only"])))
check("lock ESS is retained from the actual saved rows", all(is.finite(result$forecast$mean_lock_ess)))
check("fixed budget rejects a missing method row", reject(summarize_aim1_shift_tables(newr[-1L, ], newt, oldr, oldt, expected_R = 2L)))
bad <- newr; bad$true_ate[bad$scenario_id == "H1"] <- .15
check("fixed .15 H1 truth after shifting is rejected", reject(summarize_aim1_shift_tables(bad, newt, oldr, oldt, expected_R = 2L)))
bad <- newr; bad$true_p_c[bad$scenario_id == "H0"] <- .45
check("H0 risk mismatch is detected even when true ATE remains zero", reject(summarize_aim1_shift_tables(bad, newt, oldr, oldt, expected_R = 2L)))
bad <- newr; bad$n_cc_plan[bad$method == "planning_only"] <- bad$n_cc_plan[bad$method == "planning_only"] + 1L
check("unpaired planning targets are rejected", reject(summarize_aim1_shift_tables(bad, newt, oldr, oldt, expected_R = 2L)))
bad <- newt; bad$status[1L] <- "not_started"
check("unfinished packets cannot receive a final report", reject(summarize_aim1_shift_tables(newr, bad, oldr, oldt, expected_R = 2L)))
check("missing completed method rows are rejected", reject(summarize_aim1_shift_tables(newr[-1L, ], newt, oldr, oldt, expected_R = 2L)))
foreign <- newr[1L, ]; foreign$packet_id <- "unrequested_foreign_packet"
check("unrequested foreign method rows are rejected", reject(summarize_aim1_shift_tables(rbind(newr, foreign), newt, oldr, oldt, expected_R = 2L)))
bad <- newr; bad$ci_lower <- bad$ate - qnorm(.95) * bad$se; bad$ci_upper <- bad$ate + qnorm(.95) * bad$se
check("90 percent intervals cannot be reported as 95 percent coverage", reject(summarize_aim1_shift_tables(bad, newt, oldr, oldt, expected_R = 2L)))
bad <- newt; bad$test_only <- FALSE
check("small reporting fixtures cannot change the formal R2000 budget", reject(summarize_aim1_shift_tables(newr, bad, oldr, oldt, expected_R = 2L)))
check("lock ESS fields survive validated-record joins", all(is.finite(result$forecast$mean_lock_ess)))
paths <- file.path(tempdir(), paste0("x5-report-", c("newr", "newt", "oldr", "oldt"), ".csv"))
for (i in seq_along(paths)) utils::write.csv(list(newr, newt, oldr, oldt)[[i]], paths[[i]], row.names = FALSE, na = "")
csv <- summarize_aim1_shift_tables(paths[[1L]], paths[[2L]], paths[[3L]], paths[[4L]], expected_R = 2L)
check("CSV missing-value decoding preserves report arithmetic", isTRUE(all.equal(result, csv, tolerance = 1e-10, check.attributes = FALSE)))
unlink(paths)
check("accepted reporting namespace is unchanged", identical(namespace_before, body(get(".aim1_table_requested", asNamespace("tsahec")))))
check("reporting leaves the RNG unchanged", identical(before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL))
cat(length(checks), "reporting checks passed; patients/trials/bootstrap/formal prepare executed: 0.\n")
