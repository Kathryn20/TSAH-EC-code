# Saved-record and synthetic arithmetic checks only; no trial/RNG/bootstrap.
root <- normalizePath(Sys.getenv("TSAHEC_SUPP_TEST_ROOT", getwd()), mustWork = TRUE)
source(file.path(root, "R/reporting/supplementary_tables.R"))
assert_error <- function(code, pattern = NULL) {
  message <- tryCatch({ force(code); NULL }, error = function(e) conditionMessage(e))
  stopifnot(!is.null(message))
  if (!is.null(pattern)) stopifnot(grepl(pattern, message, fixed = TRUE))
  invisible(message)
}
check <- function(name, code) { force(code); cat("PASS:", name, "\n") }
same_rng <- function() if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
rng_before <- same_rng()

tasks <- expand.grid(replicate_id = 1:2, scenario_id = c("H0", "H1"),
  setting_id = c("high", "moderate", "low"), stringsAsFactors = FALSE)
tasks$packet_id <- paste(tasks$setting_id, tasks$scenario_id, tasks$replicate_id, sep = "-")
tasks$task_id <- paste0("fixture-", tasks$packet_id)
tasks$status <- "completed"
tasks$expected_methods <- "support|matching|planning_only|rct_only"
tasks$lambda <- c(high = .8, moderate = .5, low = .2)[tasks$setting_id]
tasks$baseline_profile <- "stable"; tasks$sensitivity <- NA_character_
tasks$test_only <- TRUE
records <- tasks[rep(seq_len(nrow(tasks)), each = 4L), c("packet_id", "task_id", "setting_id", "scenario_id", "replicate_id", "test_only")]
rownames(records) <- NULL
records$method <- rep(c("support", "matching", "planning_only", "rct_only"), nrow(tasks))
records$execution_status <- "completed"
records$M <- 10L; records$n_cc_final <- 5L; records$recruitment_evaluable <- TRUE
records$final_cc_only <- records$method == "rct_only"
records$analysis_branch <- ifelse(records$final_cc_only, "cc_only", "hybrid")
records$final_fallback_used <- FALSE; records$fallback_reason <- NA_character_
records$ate <- .02 * records$replicate_id
records$estimate_available <- TRUE; records$se <- .10; records$ci_available <- TRUE; records$ci_level <- .95

validation <- expand.grid(replicate_id = 1:6, scenario_id = c("H0", "H1"), stringsAsFactors = FALSE)
validation$task_id <- paste0("synthetic-validation-", validation$scenario_id, "-", validation$replicate_id)
validation$status <- rep(c("completed", "completed", "completed", "completed", "failed", "completed"), 2L)
validation$stage2_started <- rep(c(FALSE, FALSE, TRUE, TRUE, TRUE, TRUE), 2L)
validation$M <- rep(c(NA, 0, 10, 10, 10, 10), 2L)
validation$n_cc_final <- rep(c(0, 0, 5, 10, NA, 10), 2L)
validation$analysis_status <- rep(c("not_run", "not_run", "hybrid", "cc_only", NA, "no_valid_inference"), 2L)
validation$fallback_reason <- rep(c(NA, NA, NA, "empty_pool", NA, "bootstrap_unavailable"), 2L)
validation$phase <- "validation_debug"; validation$test_only <- TRUE
result <- summarize_supplementary_diagnostics(records, tasks, validation)
check("all requested groups remain present", {
  stopifnot(nrow(result$tableS3_fallback_limits) == 20L, nrow(result$tableS4_bootstrap_se) == 20L)
  stopifnot(all(result$status$test_only), !any(result$status$manuscript_budget_met))
})
check("S3 excludes RCT-by-design; S4 displays only moderate RCT", {
  stopifnot(!any(result$tableS3_fallback_limits$method == "rct_only"))
  rct <- subset(result$tableS4_bootstrap_se, method == "rct_only")
  stopifnot(nrow(rct) == 2L, all(rct$overlap == "moderate"), all(rct$empirical_sd_n == 2L))
})
check("S4 uses sample SD and stored bootstrap SE in percentage points", {
  stopifnot(all(abs(result$tableS4_bootstrap_se$empirical_ate_sd_pp - sqrt(2)) < 1e-12))
  stopifnot(all(result$tableS4_bootstrap_se$mean_bootstrap_se_pp == 10))
})
check("validation denominator includes later failure but excludes Stage 1 and M0", {
  z <- subset(result$tableS3_fallback_limits, scope == "independent_validation")
  stopifnot(all(z$R_requested == 6L), all(z$R_completed == 5L), all(z$denominator == 4L))
  stopifnot(all(z$final_cc_only_n == 1L), all(z$final_cc_only_unknown_n == 2L), all(is.na(z$final_cc_only_pct)))
  stopifnot(all(z$final_cc_only_lower_pct == 25), all(z$final_cc_only_upper_pct == 75))
  stopifnot(all(z$cap_reached_n == 2L), all(z$cap_unknown_n == 1L), all(z$cap_lower_pct == 50), all(z$cap_upper_pct == 75))
})
check("clinical/empty-pool use counts even when numerical fallback is false", {
  altered <- records
  i <- which(altered$method == "support" & altered$scenario_id == "H0" & altered$setting_id == "high")[[1L]]
  altered$final_cc_only[i] <- TRUE; altered$analysis_branch[i] <- "cc_only"; altered$fallback_reason[i] <- "clinically_unusable_pool"
  z <- subset(summarize_supplementary_diagnostics(altered, tasks, validation)$tableS3_fallback_limits,
    scope == "fixed_input" & scenario_id == "H0" & overlap == "high" & method == "support")
  stopifnot(z$final_cc_only_pct == 50, z$numerical_fallback_n == 0L, grepl("clinically_unusable_pool=1", z$fallback_reasons))
})
check("S4 estimates and valid-CI SEs have separate contributing counts", {
  altered <- records
  i <- which(altered$method == "support" & altered$scenario_id == "H0" & altered$setting_id == "moderate")[[1L]]
  altered$ci_available[i] <- FALSE; altered$se[i] <- 99
  z <- subset(summarize_supplementary_diagnostics(altered, tasks, validation)$tableS4_bootstrap_se,
    scenario_id == "H0" & overlap == "moderate" & method == "support")
  stopifnot(z$empirical_sd_n == 2L, z$bootstrap_se_n == 1L, z$mean_bootstrap_se_pp == 10)
  altered$estimate_available[i] <- FALSE
  z <- subset(summarize_supplementary_diagnostics(altered, tasks, validation)$tableS4_bootstrap_se,
    scenario_id == "H0" & overlap == "moderate" & method == "support")
  stopifnot(z$empirical_sd_n == 1L, is.na(z$empirical_ate_sd_pp), z$bootstrap_se_n == 1L)
})
check("failed primary tasks stay in requested rate denominators", {
  altered_tasks <- tasks; altered_tasks$status[1L] <- "failed"
  altered <- records[records$packet_id != tasks$packet_id[1L], ]
  z <- subset(summarize_supplementary_diagnostics(altered, altered_tasks, validation)$tableS3_fallback_limits,
    scope == "fixed_input" & scenario_id == "H0" & overlap == "high" & method == "support")
  stopifnot(z$denominator == 2L, z$R_completed == 1L, z$final_cc_only_unknown_n == 1L,
    is.na(z$final_cc_only_pct), z$final_cc_only_lower_pct == 0, z$final_cc_only_upper_pct == 50)
})
check("unknown validation entry is explicitly incomplete", {
  altered <- validation; altered$stage2_started[5L] <- NA
  z <- subset(summarize_supplementary_diagnostics(records, tasks, altered)$tableS3_fallback_limits,
    scope == "independent_validation" & scenario_id == "H0")
  stopifnot(z$stage2_entry_unknown == 1L, is.na(z$cap_lower_pct), is.na(z$final_cc_only_lower_pct))
})
check("explicit final branch can classify no-valid-inference without guessing", {
  altered <- validation
  altered$final_cc_only <- rep(c(NA, NA, FALSE, TRUE, NA, TRUE), 2L)
  z <- subset(summarize_supplementary_diagnostics(records, tasks, altered)$tableS3_fallback_limits,
    scope == "independent_validation")
  stopifnot(all(z$final_cc_only_n == 2L), all(z$final_cc_only_unknown_n == 1L))
})
check("missing validation is reported as not supplied", {
  z <- summarize_supplementary_diagnostics(records, tasks)
  v <- subset(z$tableS3_fallback_limits, scope == "independent_validation")
  stopifnot(all(v$execution_status == "not_supplied"), all(is.na(v$final_cc_only_pct)), z$status$execution_status[1L] == "incomplete")
})
check("duplicate/foreign/missing method records are rejected", {
  assert_error(summarize_supplementary_diagnostics(rbind(records, records[1L, ]), tasks, validation), "exactly match")
  assert_error(summarize_supplementary_diagnostics(records[-1L, ], tasks, validation), "exactly match")
  altered <- records; altered$packet_id[1L] <- "foreign"
  assert_error(summarize_supplementary_diagnostics(altered, tasks, validation), "exactly match")
})
check("missing diagnostics fields, wrong phase/CI and cap violations are rejected", {
  assert_error(summarize_supplementary_diagnostics(records, tasks, validation[, setdiff(names(validation), "stage2_started")]), "missing")
  altered <- validation; altered$phase <- "calibration_debug"
  assert_error(summarize_supplementary_diagnostics(records, tasks, altered), "validation records")
  altered <- records; altered$ci_level[1L] <- .90
  assert_error(summarize_supplementary_diagnostics(altered, tasks, validation), "95%")
  altered <- records; altered$n_cc_final[1L] <- 11
  assert_error(summarize_supplementary_diagnostics(altered, tasks, validation), "enrollment")
  altered <- validation; altered$n_cc_final[3L] <- 11
  assert_error(summarize_supplementary_diagnostics(records, tasks, altered), "target/enrollment")
})
check("mixed numerical inputs and contradictory estimate availability are rejected", {
  altered <- records; altered$B <- 11L
  changed_tasks <- tasks; changed_tasks$B <- 10L
  assert_error(summarize_supplementary_diagnostics(altered, changed_tasks, validation), "disagree on B")
  altered <- records; altered$estimate_available[1L] <- FALSE
  assert_error(summarize_supplementary_diagnostics(altered, tasks, validation), "95%")
})
check("all-unavailable estimates remain unavailable with separate SE counts", {
  altered <- records
  index <- altered$method == "support" & altered$scenario_id == "H0" & altered$setting_id == "high"
  altered$estimate_available[index] <- FALSE; altered$ate[index] <- NA_real_
  altered$ci_available[index] <- FALSE; altered$se[index] <- NA_real_
  z <- subset(summarize_supplementary_diagnostics(altered, tasks, validation)$tableS4_bootstrap_se,
    scenario_id == "H0" & overlap == "high" & method == "support")
  stopifnot(z$empirical_sd_n == 0L, z$bootstrap_se_n == 0L,
    is.na(z$empirical_ate_sd_pp), is.na(z$mean_bootstrap_se_pp))
})
check("formal validation rejects an incomplete requested R4000 denominator", {
  altered <- validation
  altered$phase <- "validation"; altered$test_only <- FALSE
  altered$B <- altered$B_boot <- 1000L; altered$n_s <- 70L
  altered$rule_id <- "synthetic_metadata_must_be_rejected"
  assert_error(.supp_diag_validation(altered, FALSE), "budget or frozen rule differs")
})
validation_metadata <- data.frame(task_id = paste0("TEST_ONLY_METADATA_", seq_len(8000L)),
  scenario_id = rep(c("H0", "H1"), each = 4000L), status = "completed", stage2_started = FALSE,
  M = 0L, n_cc_final = 0L, analysis_status = "not_run", fallback_reason = NA_character_,
  phase = "validation_debug", test_only = TRUE, stringsAsFactors = FALSE)
entry <- c(seq_len(714L), 4000L + seq_len(3641L))
validation_metadata$stage2_started[entry] <- TRUE
validation_metadata$M[entry] <- 155L
validation_metadata$n_cc_final[entry] <- 42L
validation_metadata$analysis_status[entry] <- "hybrid"
check("R4000 arithmetic retains Stage 2 denominators 714 and 3641", {
  z <- subset(summarize_supplementary_diagnostics(records, tasks, validation_metadata)$tableS3_fallback_limits,
    scope == "independent_validation")
  stopifnot(all(z$R_requested == 4000L), identical(z$denominator, c(714L, 3641L)), all(z$test_only))
})
check("read-only arithmetic is deterministic and does not create RNG state", {
  stopifnot(identical(result, summarize_supplementary_diagnostics(records, tasks, validation)))
  stopifnot(identical(rng_before, same_rng()))
})

out_parent <- Sys.getenv("TSAHEC_SUPP_TEST_OUT", file.path(root, "results/supplementary_implementation/20261124/reporting"))
dir.create(out_parent, recursive = TRUE, showWarnings = FALSE)
fixture_export <- tempfile("synthetic_reporting_", tmpdir = out_parent)
export_supplementary_diagnostics(records, tasks, validation, fixture_export)
check("exports require a fresh directory and create only deterministic CSVs", {
  stopifnot(setequal(list.files(fixture_export), c("tableS3_fallback_limits.csv", "tableS4_bootstrap_se.csv", "diagnostics_status.csv")))
  assert_error(export_supplementary_diagnostics(records, tasks, validation, fixture_export), "new")
})

saved <- file.path(root, "results/aim1_rcc_results/20261124_7OlhbA/aim1_results_for_overleaf.7OlhbA")
if (file.exists(file.path(saved, "method_records.csv"))) {
  input <- file.path(saved, c("method_records.csv", "task_status.csv", "tables/table6.csv"))
  before <- tools::md5sum(input)
  actual <- summarize_supplementary_diagnostics(input[[1L]], input[[2L]])
  fixed <- subset(actual$tableS3_fallback_limits, scope == "fixed_input")
  table6 <- read.csv(input[[3L]], stringsAsFactors = FALSE)
  key <- function(z) paste(z$scenario_id, z$overlap, z$method)
  lookup <- table6[match(key(actual$tableS4_bootstrap_se), key(table6)), ]
  independent_sd <- sqrt(lookup$R_completed / (lookup$R_completed - 1) * (lookup$ate_rmse_pp^2 - lookup$ate_bias_pp^2))
  check("all saved primary S3 groups have R2000 and zero fallback/cap attainment", {
    stopifnot(nrow(fixed) == 18L, all(fixed$denominator == 2000L), all(fixed$final_cc_only_pct == 0), all(fixed$cap_reached_pct == 0))
  })
  check("saved S4 empirical SD independently matches Table 6 bias/RMSE identity", {
    stopifnot(max(abs(actual$tableS4_bootstrap_se$empirical_ate_sd_pp - independent_sd)) < 1e-9)
  })
  raw <- read.csv(input[[1L]], stringsAsFactors = FALSE, na.strings = c("", "NA"))
  stable <- raw[is.na(raw$sensitivity), ]
  reconstructed <- vapply(seq_len(nrow(actual$tableS4_bootstrap_se)), function(i) {
    z <- actual$tableS4_bootstrap_se[i, ]
    g <- stable[stable$scenario_id == z$scenario_id & stable$method == z$method &
      stable$lambda == c(high = .8, moderate = .5, low = .2)[[z$overlap]] & stable$ci_available, ]
    100 * mean((g$ci_upper - g$ci_lower) / (2 * qnorm(.975)))
  }, numeric(1))
  check("saved S4 mean SE independently matches 95% interval widths", {
    stopifnot(max(abs(actual$tableS4_bootstrap_se$mean_bootstrap_se_pp - reconstructed)) < 1e-10)
  })
  check("foreign formal-rule metadata is rejected before report production", {
    wrong <- validation_metadata
    wrong$phase <- "validation"; wrong$test_only <- FALSE
    wrong$B <- wrong$B_boot <- 1000L; wrong$n_s <- 70L
    wrong$rule_id <- "FOREIGN_RULE_SYNTHETIC_METADATA_MUST_BE_REJECTED"
    assert_error(summarize_supplementary_diagnostics(input[[1L]], input[[2L]], wrong), "different frozen rules")
  })
  saved_export <- tempfile("saved_primary_reporting_", tmpdir = out_parent)
  export_supplementary_diagnostics(input[[1L]], input[[2L]], output_dir = saved_export)
  check("original completed-audit hashes are unchanged", stopifnot(identical(before, tools::md5sum(input))))
  cat("Saved-primary reporting outputs:", saved_export, "\n")
}
cat("PASS: reporting tests completed; trials/bootstrap/RNG allocation = 0\n")
