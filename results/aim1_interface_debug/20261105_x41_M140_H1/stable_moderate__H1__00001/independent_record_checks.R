# Read saved artifacts only. No engine, DGP, RNG, analysis or bootstrap is called.
root <- dirname(normalizePath(sub("^--file=", "", commandArgs(FALSE)[grepl("^--file=", commandArgs(FALSE))])))
replicate <- readRDS(file.path(root, "replicate.rds"))
packet <- readRDS(file.path(root, "shared_packet.rds"))
plan <- readRDS(file.path(root, "plan.rds"))
rows <- read.csv(file.path(root, "method_records.csv"), stringsAsFactors = FALSE)
checks <- list()
equal <- function(x, y) {
  if (length(x) != length(y) || any(is.na(x) != is.na(y))) return(FALSE)
  keep <- !is.na(x)
  if (!any(keep)) return(TRUE)
  if (is.numeric(x) && is.numeric(y)) return(all(abs(x[keep] - y[keep]) <= 1e-10))
  identical(as.character(x[keep]), as.character(y[keep]))
}
check <- function(name, value, detail = "") {
  checks[[length(checks) + 1L]] <<- data.frame(check = name,
    passed = isTRUE(value), detail = detail, stringsAsFactors = FALSE)
}
value <- function(method, field, expected) {
  check(paste(method, field, sep = "::"), equal(rows[rows$method == method, field], expected))
}
hash <- function(x) {
  path <- tempfile("independent-integrity-")
  on.exit(unlink(path))
  writeBin(serialize(x, NULL, version = 3L), path)
  unname(tools::md5sum(path))
}
ess <- function(w) sum(w)^2 / sum(w^2)
reason <- function(x) {
  x <- x[!is.na(x) & nzchar(x)]
  if (length(x)) paste(x, collapse = "; ") else NA_character_
}
check("completed_four_rows_102_scalar_columns", nrow(rows) == 4L && ncol(rows) == 102L &&
  identical(rows$method, c("support", "matching", "planning_only", "rct_only")))
for (column in names(rows)) check(paste0("csv_rds_all_rows::", column),
  equal(rows[[column]], replicate$method_records[[column]]))
check("shared_packet_rds_equivalent", isTRUE(all.equal(packet, replicate$shared_packet)),
      "Separate RDS reads reconstruct model environments; compare object contents.")
check("plan_integrity", identical(plan$signature, hash(unclass(plan)[setdiff(names(plan), "signature")])))
check("source_fingerprints", identical(plan$source$fingerprints$md5,
  unname(tools::md5sum(plan$source$fingerprints$path))))
check("prior_registry_fingerprints", identical(plan$source$prior_rng_fingerprints$md5,
  unname(tools::md5sum(plan$source$prior_rng_fingerprints$path))))
manifest <- read.csv(file.path(root, "artifact_manifest.csv"), stringsAsFactors = FALSE)
check("original_artifact_manifest", identical(manifest$md5,
  unname(tools::md5sum(file.path(root, manifest$file)))))
schedule <- read.csv(file.path(root, "rng_schedule.csv"), stringsAsFactors = FALSE)
prior <- lapply(plan$spec$prior_rng_schedule_files, read.csv, stringsAsFactors = FALSE)
prior_states <- unique(unlist(lapply(prior, `[[`, "rng_state"), use.names = FALSE))
check("16_unique_component_states", nrow(schedule) == 16L && !anyDuplicated(schedule$rng_state))
check("438_declared_prior_schedules_checked", length(prior) == 438L)
check("component_states_not_reused", !any(schedule$rng_state %in% prior_states),
      paste(length(prior_states), "unique explicitly registered prior states"))
check("no_stage1_or_baseline_outcomes", all(vapply(packet$data[c("stage1", "historical", "trial_candidates")],
  function(x) !"Y" %in% names(x), logical(1))))
check("same_support_planning_only_plan", identical(replicate$method_results$support$plan,
  replicate$method_results$planning_only$plan))
check("same_normal_scores_support_matching", identical(packet$support_plan$planning_bank$predictive_scores,
  packet$matching_plan$predictive_scores))
check("same_initial_labels_support_planning_only", identical(
  replicate$method_results$support$implementation$allocation$initial,
  replicate$method_results$planning_only$implementation$allocation$initial))
check("common_outcome_bank_integrity", identical(packet$outcome_bank$signature,
  hash(packet$outcome_bank[setdiff(names(packet$outcome_bank), "signature")])))
pairings <- list()
for (method in rows$method) {
  result_path <- file.path(root, "methods", method, "result.rds")
  z <- readRDS(result_path)
  check(paste0(method, "::method_rds_equivalent"), isTRUE(all.equal(z, replicate$method_results[[method]])))
  p <- z$plan; im <- z$implementation; op <- im$operation; a <- z$analysis
  trial <- z$outcomes$trial; cfg <- packet$config
  rct <- method == "rct_only"; operational <- method %in% c("support", "matching")
  n_e <- sum(trial$arm == "E"); n_cc <- sum(trial$arm == "CC")
  expect <- list(plan_id = plan$plan_id, task_id = replicate$task$task_id,
    packet_id = replicate$task$packet_id, setting_id = replicate$task$setting_id,
    scenario_id = replicate$task$scenario_id, replicate_id = replicate$task$replicate_id,
    lambda = replicate$task$lambda, method = method,
    manuscript_commit = plan$source$manuscript_commit,
    n_S = cfg$n_S, x = cfg$x, M = cfg$M, n_H = cfg$n_H, B = cfg$B,
    B_boot = cfg$B_boot, alpha_star = cfg$alpha_star,
    run_type = "aim1_fixed_input_debug", test_only = TRUE, M_source = plan$M_source,
    calibration_status = plan$calibration_status, validation_status = plan$validation_status,
    execution_status = "completed", audit_path = result_path,
    audit_hash = unname(tools::md5sum(result_path)), planning_applicable = !rct,
    planning_status = if (rct) "not_applicable" else p$status,
    planning_reason = if (rct) NA_character_ else reason(p$reason),
    planning_ess = if (rct) NA_real_ else median(p$draws$ess),
    planning_ec_credit = if (rct) NA_real_ else p$ec_credit,
    n_cc_plan = if (rct) cfg$M else p$n_cc_plan,
    initial_e_allocation_pct = 100 * cfg$M / (cfg$M + p$n_cc_plan),
    prediction_draws_requested = if (rct) NA_integer_ else cfg$B,
    prediction_draws_generated = if (rct) NA_integer_ else sum(p$draws$state != "not_generated"),
    prediction_ess_available = if (rct) NA_integer_ else sum(p$draws$available),
    checkpoint_applicable = operational,
    checkpoint_index = if (operational) im$allocation$trigger_index else NA_integer_,
    threshold_e = if (operational) ceiling(cfg$kappa * cfg$M) else NA_integer_,
    threshold_cc = if (operational) ceiling(cfg$kappa * p$n_cc_plan) else NA_integer_,
    n_e_op = if (operational) op$n_e else NA_integer_,
    n_cc_op = if (operational) op$n_cc else NA_integer_,
    overshoot_e = if (operational) op$n_e - ceiling(cfg$kappa * cfg$M) else NA_integer_,
    overshoot_cc = if (operational) op$n_cc - ceiling(cfg$kappa * p$n_cc_plan) else NA_integer_,
    lock_stage = if (rct) "not_applicable" else if (operational) "operational_checkpoint" else "end_recruitment",
    lock_index = if (rct) NA_integer_ else if (operational) op$n_e + op$n_cc else nrow(trial),
    n_e_lock = if (rct) NA_integer_ else if (operational) op$n_e else n_e,
    n_cc_lock = if (rct) NA_integer_ else if (operational) op$n_cc else n_cc,
    n_screened_ec = if (is.null(op$screened_ids)) NA_integer_ else length(op$screened_ids),
    n_locked_ec = nrow(im$locked_ec), ec_eligible = if (rct) NA else im$ec_eligible,
    lock_status = if (rct) "not_applicable" else if (operational) op$status else im$lock_status,
    ess_lock = if (rct) NA_real_ else if (operational) ess(op$weights$weights) else im$ess_lock,
    lock_ec_credit = if (rct) NA_real_ else if (operational) op$ec_credit else im$lock_ec_credit,
    operational_applicable = operational,
    operational_status = if (operational) op$status else "not_applicable",
    ess_op = if (operational) ess(op$weights$weights) else NA_real_,
    operational_ec_credit = if (operational) op$ec_credit else NA_real_,
    delta_ess = if (operational) op$ess - p$planning_ess else NA_real_,
    delta_ess_evaluable = operational,
    ess_below_plan = if (operational) op$ess < p$planning_ess else NA,
    recruitment_evaluable = TRUE,
    n_cc_required = if (operational) max(ceiling(cfg$rho_min * cfg$M), ceiling(cfg$M - op$ec_credit)) else NA_integer_,
    n_cc_target_final = op$n_cc_final, n_e_final = n_e, n_cc_final = n_cc,
    N2 = nrow(trial), topup_applicable = !rct,
    topup_occurred = if (rct) NA else n_cc > p$n_cc_plan,
    topup_count = if (rct) NA_integer_ else n_cc - p$n_cc_plan,
    remaining_cc_at_lock = if (operational) n_cc - op$n_cc else NA_integer_,
    saved_n_vs_rct = 2 * cfg$M - nrow(trial),
    saving_pct_vs_rct = 100 * (1 - nrow(trial) / (2 * cfg$M)),
    true_p_e = packet$data$truth$p1, true_p_c = packet$data$truth$p0,
    true_ate = packet$data$truth$p1 - packet$data$truth$p0,
    ate = a$estimate, estimate_available = is.finite(a$estimate),
    estimation_error = a$estimate - packet$data$truth$tau,
    se = sd(a$bootstrap$estimate[a$bootstrap$branch == a$analysis_branch]),
    se_available = is.finite(a$se) && a$se > 0,
    ci_lower = a$estimate - qnorm(1 - cfg$alpha_star) * a$se,
    ci_upper = a$estimate + qnorm(1 - cfg$alpha_star) * a$se,
    ci_level = 1 - 2 * cfg$alpha_star, ci_available = a$ci_available,
    ci_covers_truth = a$ci_lower <= packet$data$truth$tau && a$ci_upper >= packet$data$truth$tau,
    p_one_sided = pnorm(a$estimate / a$se, lower.tail = FALSE),
    phi2 = as.integer(a$estimate / a$se > qnorm(1 - cfg$alpha_star)),
    decision_known = TRUE, decision_state = if (a$phi2) "known_positive" else "known_non_rejection",
    analysis_branch = a$analysis_branch, analysis_status = a$analysis_status,
    final_ec_ess = if (rct) NA_real_ else ess(a$weights$weight),
    final_ec_ess_status = if (rct) "not_applicable_no_ec_by_design" else "used_hybrid",
    final_cc_only = rct, final_fallback_used = FALSE,
    fallback_reason = reason(a$fallback_reason),
    hybrid_boot_attempted = sum(a$bootstrap$branch == "hybrid"),
    hybrid_boot_valid = sum(a$bootstrap$branch == "hybrid" & a$bootstrap$valid),
    cc_boot_attempted = sum(a$bootstrap$branch == "cc_only"),
    cc_boot_valid = sum(a$bootstrap$branch == "cc_only" & a$bootstrap$valid),
    data_or_software_error = FALSE, unresolved = FALSE)
  check(paste0(method, "::all_102_fields_accounted_for"),
    setequal(c(names(expect), "runtime_seconds"), names(rows)))
  for (field in names(expect)) value(method, field, expect[[field]])
  check(paste0(method, "::observed_nonnegative_runtime"),
    is.finite(rows$runtime_seconds[rows$method == method]) && rows$runtime_seconds[rows$method == method] >= 0)
  check(paste0(method, "::baseline_only_implementation"),
    !"Y" %in% names(im$trial) && !"Y" %in% names(im$locked_ec))
  check(paste0(method, "::lock_unchanged"), identical(im$locked_ec$id, a$locked_ids))
  bank <- packet$outcome_bank$trial
  i <- match(trial$id, bank$id)
  expected_y <- ifelse(trial$arm == "E", bank$Y_E[i], bank$Y_CC[i])
  check(paste0(method, "::ID_arm_outcomes_from_shared_bank"), identical(trial$Y, as.integer(expected_y)))
  pairing <- z$outcomes$pairing
  check(paste0(method, "::uniform_probability_outcome_identity"),
    all(pairing$Y == as.integer(pairing$uniform < pairing$response_probability)))
  pairings[[method]] <- pairing
  historical <- z$outcomes$historical
  hi <- match(historical$id, packet$outcome_bank$historical$id)
  check(paste0(method, "::historical_outcomes_by_ID"),
    identical(historical$Y, packet$outcome_bank$historical$Y[hi]))
  mu_e <- mean(trial$Y[trial$arm == "E"])
  mu_cc <- mean(trial$Y[trial$arm == "CC"])
  if (rct) independent_ate <- mu_e - mu_cc else {
    wi <- match(a$weights$id, historical$id)
    mu_ec <- weighted.mean(historical$Y[wi], a$weights$weight)
    omega <- min(ess(a$weights$weight) / (n_cc + ess(a$weights$weight)), 1 - cfg$rho_min)
    independent_ate <- mu_e - ((1 - omega) * mu_cc + omega * mu_ec)
  }
  check(paste0(method, "::independent_ATE_arithmetic"), equal(independent_ate, a$estimate))
  bootstrap_indices <- a$bootstrap_indices[[a$analysis_branch]]
  check(paste0(method, "::100_saved_bootstrap_index_sets"), length(bootstrap_indices) == cfg$B_boot)
  check(paste0(method, "::bootstrap_duplicates_preserved"),
    all(vapply(bootstrap_indices, function(index) anyDuplicated(index$E) > 0L && anyDuplicated(index$CC) > 0L, logical(1))))
}
for (pair in combn(names(pairings), 2, simplify = FALSE)) {
  l <- pairings[[pair[1]]]; r <- pairings[[pair[2]]]
  index <- match(l$outcome_key, r$outcome_key); both <- !is.na(index)
  check(paste0("pairing::", paste(pair, collapse = "__")), all(vapply(
    c("uniform", "response_probability", "Y"), function(field) equal(l[[field]][both], r[[field]][index[both]]), logical(1))),
    paste(sum(both), "shared ID-arm or historical keys"))
}
result <- do.call(rbind, checks)
write.csv(result, file.path(root, "independent_record_checks.csv"), row.names = FALSE)
print(result[!result$passed, ], row.names = FALSE)
cat("Independent artifact checks:", sum(result$passed), "/", nrow(result), "passed\n")
stopifnot(all(result$passed))
