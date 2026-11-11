# Deterministic arithmetic/denominator tests only; no simulation population.
run_simulation_summary_tests <- function() {
  checks <- 0L
  check <- function(ok, label) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Simulation-summary check failed: ", label, call. = FALSE)
  }
  errors <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-12))
  records <- data.frame(task_id = paste0("task", 1:8), phase = "workflow",
    scenario_id = "H1", profile_id = "B50_boot100", rule_id = "test-only",
    replicate_id = 1:8,
    status = c(rep("completed", 6), "failed", "not_started"),
    path = c("stage1_futility", "stage1_early_positive", "continuation_M0",
             rep("stage2_completed", 3), NA, NA),
    stage2_started = c(FALSE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE, NA),
    phi_pos = c(0L, 1L, 0L, 1L, 0L, 0L, NA, NA),
    phi2 = c(NA, NA, NA, 1L, 0L, 0L, NA, NA),
    stage1_positive = c(0L, 1L, 0L, 0L, 0L, 0L, 0L, NA),
    stage2_positive = c(0L, 0L, 0L, 1L, 0L, 0L, NA, NA),
    n_s = c(rep(68L, 7), NA), n_e = c(0L, 0L, 0L, 140L, 140L, 140L, NA, NA),
    n_cc = c(0L, 0L, 0L, 62L, 92L, 140L, NA, NA),
    n_new = c(68L, 68L, 68L, 270L, 300L, 348L, NA, NA),
    n_cc_plan = c(NA, NA, NA, 50L, 60L, 140L, NA, NA),
    n_cc_final = c(0L, 0L, 0L, 62L, 92L, 140L, NA, NA),
    n_locked_ec = c(0L, 0L, 0L, 106L, 0L, 0L, NA, NA),
    estimate = c(NA, NA, NA, .20, .10, NA, NA, NA),
    se = c(NA, NA, NA, .05, .08, NA, NA, NA),
    true_ate = c(rep(.15, 7), NA),
    ci_available = c(FALSE, FALSE, FALSE, TRUE, TRUE, FALSE, NA, NA),
    ci_lower = c(NA, NA, NA, .10, -.10, NA, NA, NA),
    ci_upper = c(NA, NA, NA, .30, .30, NA, NA, NA),
    ess_plan = c(NA, NA, NA, 0, NA, NA, NA, NA),
    ess_op = c(NA, NA, NA, 10, 0, NA, NA, NA),
    ess_final = c(NA, NA, NA, 15, 0, NA, NA, NA),
    ec_eligible = c(NA, NA, NA, TRUE, FALSE, FALSE, NA, NA),
    analysis_status = c(rep("not_run", 3), "hybrid", "cc_only", "cc_inference_unavailable", NA, NA),
    fallback_reason = c(rep(NA_character_, 4), "empty_ec", "cc_bootstrap_unavailable", "software_error", NA),
    stringsAsFactors = FALSE)
  result <- summarize_trial_records(records)
  s <- result$groups
  check(identical(names(result), c("groups", "paths", "statuses", "analysis_statuses", "fallbacks", "ess")),
        "stable summary bundle")
  check(nrow(s) == 1L && s$R_requested == 8L && s$R_completed == 6L &&
        s$R_failed == 1L && s$R_not_started == 1L, "requested status accounting")
  check(s$decisions_known == 6L && s$decisions_unknown == 2L &&
        s$positive_count == 2L && s$stage1_positive_count == 1L && s$stage2_positive_count == 1L,
        "unknown phi_pos retained; early-stop phi2 NA remains known")
  check(is.na(s$positive_probability) && is.na(s$positive_mcse) &&
        near(s$positive_lower, .25) && near(s$positive_upper, .50),
        "partial-run bounds use requested denominator without point estimate")
  check(is.na(s$stage1_positive_probability) && is.na(s$stage2_positive_probability),
        "incomplete contributions do not claim full probabilities")
  check(s$enrollment_known == 6L && s$enrollment_unknown == 2L &&
        is.na(s$expected_total_enrollment) && s$completed_enrollment_n == 6L &&
        near(s$completed_enrollment_mean_diagnostic, 187),
        "partial enrollment only has explicitly labelled completed diagnostic")
  check(s$R_stage2_entered == 4L && s$R_stage2_entry_unknown == 1L &&
        !s$stage2_denominator_complete && s$stage2_decisions_known == 3L &&
        s$stage2_decisions_unknown == 1L && is.na(s$stage2_rejection_probability),
        "conditional Stage 2 denominator records unknown membership")
  check(near(s$stage2_rejection_lower, .20) && near(s$stage2_rejection_upper, .60),
        "conditional bounds allow unknown Stage 2 entry")
  check(s$N_est == 2L && near(s$bias, 0) && near(s$rmse, .05) &&
        near(s$estimate_availability_among_known_stage2, .50),
        "bias and RMSE use finite ATE estimates and report availability")
  check(s$N_CI == 2L && near(s$ci_availability_among_known_stage2, .50) &&
        near(s$coverage_given_available_CI, 1),
        "CC-only intervals count; unavailable inference not recoded as missing coverage")
  check(s$cc_topup_n == 3L && s$cc_topup_trigger_count == 2L && near(s$cc_topup_mean, 44/3),
        "CC initial/final commitments and capped top-up diagnostic")
  check(s$ec_eligibility_known == 3L && s$ec_eligible_count == 1L && s$locked_ec_n == 3L,
        "lock membership and eligibility availability separate")
  e <- result$ess
  check(e$n_available[e$metric == "ess_plan"] == 1L &&
        e$n_actual_zero[e$metric == "ess_plan"] == 1L &&
        e$mean_given_available[e$metric == "ess_plan"] == 0 &&
        e$n_unavailable_among_known_stage2[e$metric == "ess_plan"] == 3L,
        "empty-pool zero ESS survives while unavailable ESS stays distinct")
  check(e$n_available[e$metric == "ess_op"] == 2L &&
        near(e$mean_given_available[e$metric == "ess_op"], 5) &&
        near(e$availability_among_known_stage2[e$metric == "ess_op"], .50),
        "ESS mean includes zero and reports its conditional availability")
  check(sum(result$paths$n) == 8L &&
        result$paths$n[result$paths$category == "unavailable"] == 2L,
        "path counts retain failed and pending rows")
  check(sum(result$statuses$n) == 8L && sum(result$analysis_statuses$n) == 8L &&
        sum(result$fallbacks$n) == 8L, "categorical summaries retain all requested rows")
  check(s$positive_probability_label == "pi1_plus_reference_alternative" &&
        s$test_only && s$calibration_status == "not_calibrated" &&
        s$validation_status == "not_performed", "pilot interpretation remains explicit")

  full <- summarize_trial_records(records[1:6, ])$groups
  check(full$decisions_unknown == 0L && near(full$positive_probability, 2/6) &&
        near(full$positive_mcse, sqrt((2/6)*(4/6)/6)) &&
        near(full$positive_lower, 2/6) && near(full$positive_upper, 2/6),
        "complete requested probability and binomial MCSE")
  check(near(full$stage1_positive_probability, 1/6) &&
        near(full$stage2_positive_probability, 1/6) &&
        near(full$expected_total_enrollment, 187),
        "two mutually exclusive positive contributions and full enrollment")
  check(near(full$expected_total_enrollment_mcse, stats::sd(records$n_new[1:6]) / sqrt(6)) &&
        is.na(s$expected_total_enrollment_mcse), "enrollment MCSE requires complete requested enrollment")
  check(full$R_stage2_entered == 3L && full$stage2_denominator_complete &&
        near(full$stage2_rejection_probability, 1/3) &&
        near(full$ci_availability_among_known_stage2, 2/3),
        "Stage 2 conditional rate uses entered denominator including terminal inference fallback")

  early <- summarize_trial_records(records[1:3, ])
  check(early$groups$decisions_unknown == 0L && near(early$groups$positive_probability, 1/3) &&
        early$groups$R_stage2_entered == 0L && is.na(early$groups$stage2_rejection_probability),
        "all early stops have known program decisions and no invented comparative probability")
  check(all(early$ess$n_available == 0L) && all(is.na(early$ess$mean_given_available)),
        "not-run ESS never converted to actual zero")
  check(early$groups$N_est == 0L && early$groups$N_CI == 0L &&
        is.na(early$groups$bias) && is.na(early$groups$coverage_given_available_CI),
        "no Stage 2 produces no artificial estimator/inference summary")
  changed <- records[1:6, ]; changed$scenario_id <- "H0"; changed$profile_id <- "B20_boot20"
  changed$task_id <- paste0("other", 1:6)
  grouped <- summarize_trial_records(rbind(records, changed))
  check(nrow(grouped$groups) == 2L && all(sort(grouped$groups$R_requested) == c(6L, 8L)) &&
        any(grouped$groups$positive_probability_label == "pi0_plus_reference_null"),
        "scenarios and paired profiles are never pooled")
  changed <- records[1:6, ]; changed$ci_upper[4] <- .12
  check(near(summarize_trial_records(changed)$groups$coverage_given_available_CI, .5),
        "coverage arithmetic checked against known truth")
  minimal <- records[1:3, setdiff(names(records), c("ess_plan", "ess_op", "ess_final",
    "estimate", "se", "ci_lower", "ci_upper", "n_cc_plan", "n_cc_final", "n_locked_ec",
    "analysis_status", "fallback_reason", "ec_eligible", "rule_id"))]
  check(is.na(summarize_trial_records(minimal)$groups$bias), "optional unavailable metrics filled as NA")

  check(is.na(s$ci_level), "legacy interval level remains unknown rather than being labelled 95 percent")
  labelled <- records
  labelled$ci_level <- ifelse(labelled$ci_available %in% TRUE, .95, NA_real_)
  labelled_summary <- summarize_trial_records(labelled)$groups
  check(near(labelled_summary$ci_level, .95) &&
        identical(labelled_summary[, setdiff(names(s), "ci_level")], s[, setdiff(names(s), "ci_level")]),
        "CI-level metadata preserves existing summary arithmetic and decisions")
  bad <- labelled; bad$ci_level[4] <- .90
  check(errors(summarize_trial_records(bad)), "90 and 95 percent intervals cannot be pooled")
  bad <- labelled; bad$ci_level[4] <- NA_real_
  check(errors(summarize_trial_records(bad)), "known and unknown interval levels cannot be pooled")
  for (invalid in list(0, 1, Inf, "0.95")) {
    bad <- labelled; bad$ci_level[4] <- invalid
    check(errors(summarize_trial_records(bad)), "malformed CI level rejected")
  }
  batch_env <- new.env(parent = environment())
  sys.source("R/simulation/simulation_replicates.R", envir = batch_env)
  blank <- batch_env$.batch4_blank_records(list(tasks = data.frame(task_id = "ci-level")))
  filled <- batch_env$.batch4_put_record(blank, 1L, list(ci_level = .95), "completed")
  check(is.na(blank$ci_level) && near(filled$ci_level, .95),
        "batch record schema retains the analysis CI level")
  csv <- paste(capture.output(utils::write.csv(filled, row.names = FALSE)), collapse = "\n")
  check(near(utils::read.csv(text = csv)$ci_level, .95), "CI level survives batch CSV round-trip")

  bad <- records; bad$task_id[2] <- bad$task_id[1]
  check(errors(summarize_trial_records(bad)), "duplicate task rejected")
  bad <- records; bad$status[1] <- "dropped"
  check(errors(summarize_trial_records(bad)), "unknown status rejected")
  for (invalid in list(1.5, Inf, "1")) {
    bad <- records; bad$phi_pos[1] <- invalid
    check(errors(summarize_trial_records(bad)), "malformed binary not truncated or coerced")
  }
  bad <- records; bad$phi2[1] <- 0L
  check(errors(summarize_trial_records(bad)), "early-stop phi2 cannot be a fabricated statistical result")
  bad <- records; bad$phi_pos[2] <- 0L
  check(errors(summarize_trial_records(bad)), "decision components checked")
  bad <- records; bad$path[4] <- "stage1_futility"
  check(errors(summarize_trial_records(bad)), "path and Stage 2 membership checked")
  bad <- records; bad$true_ate[4] <- NA
  check(errors(summarize_trial_records(bad)), "completed truth cannot silently disappear")
  bad <- records; bad$ci_lower[4] <- NA
  check(errors(summarize_trial_records(bad)), "available interval must have endpoints")
  bad <- records; bad$ess_plan[4] <- -1
  check(errors(summarize_trial_records(bad)), "negative ESS rejected")
  bad <- records; bad$n_cc_final[4] <- 49L
  check(errors(summarize_trial_records(bad)), "CC commitment reduction rejected")
  bad <- records; bad$n_new[1] <- 68.5
  check(errors(summarize_trial_records(bad)), "noninteger enrollment rejected")
  check(errors(summarize_trial_records(records, group_by = c("scenario_id"))),
        "caller cannot silently pool profiles or phases")
  check(errors(summarize_trial_records(records[FALSE, ])), "empty batch rejected")
  check(errors(summarize_trial_records(records[, setdiff(names(records), "task_id")])),
        "missing task identity rejected")
  cat("Simulation-summary checks passed:", checks, "\n")
  invisible(checks)
}

if (sys.nframe() == 0L) {
  source("R/simulation/simulation_summary.R")
  run_simulation_summary_tests()
}
