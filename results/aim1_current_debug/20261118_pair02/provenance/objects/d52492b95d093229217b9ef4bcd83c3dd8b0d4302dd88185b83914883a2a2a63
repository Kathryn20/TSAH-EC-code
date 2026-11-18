# Scalar records for fixed-input Aim 1 method comparisons (Section 7, Tables 3-7).
# Full fits, IDs, draws, allocations and review records belong in the RDS audit.

# Purpose: translate one completed method result without changing its statistics.
# Inputs: frozen Aim 1 plan/task, method config, observed method result, runtime,
# and optional audit identity. No RNG or patient generation is performed here.
# Output: one typed scalar data.frame row. Interface/data errors stop; they are
# never represented as statistical non-rejections. Operational quantities are
# not applicable to planning-only/RCT; CC-only final ESS is not a measured zero.
aim1_method_record <- function(plan, task, method, config, method_result, elapsed,
                               audit_path = NA_character_,
                               audit_hash = NA_character_) {
  if (!is.list(plan) || !is.list(task) || !is.list(config) ||
      !is.list(method_result)) {
    stop("Aim 1 records require plan, task, config and method result lists.",
         call. = FALSE)
  }
  scalar <- function(value, name, type = "numeric", missing = NA_real_) {
    if (is.null(value)) value <- missing
    if (length(value) != 1L || is.list(value)) {
      stop(name, " must be a scalar.", call. = FALSE)
    }
    if (type == "character") {
      if (!is.character(value)) stop(name, " must be character.", call. = FALSE)
      return(unname(value))
    }
    if (type == "logical") {
      if (!is.logical(value)) stop(name, " must be logical.", call. = FALSE)
      return(unname(value))
    }
    if (!is.numeric(value) || (!is.na(value) && !is.finite(value))) {
      stop(name, " must be finite numeric or NA.", call. = FALSE)
    }
    if (type == "integer") {
      if (!is.na(value) && value != floor(value)) {
        stop(name, " must be an integer or NA.", call. = FALSE)
      }
      return(as.integer(value))
    }
    as.numeric(value)
  }
  num <- function(z, name) scalar(z, name)
  int <- function(z, name) scalar(z, name, "integer", NA_integer_)
  chr <- function(z, name) scalar(z, name, "character", NA_character_)
  flag <- function(z, name) scalar(z, name, "logical", NA)
  reason <- function(z, name) {
    if (is.null(z) || !length(z)) return(NA_character_)
    if (!is.character(z)) stop(name, " must contain character reasons.", call. = FALSE)
    z <- z[!is.na(z) & nzchar(z)]
    if (length(z)) paste(z, collapse = "; ") else NA_character_
  }
  first <- function(...) {
    values <- list(...)
    for (z in values) if (!is.null(z)) return(z)
    NULL
  }
  method <- chr(method, "method")
  if (is.na(method) || !method %in% c("support", "matching", "planning_only", "rct_only")) {
    stop("Unknown Aim 1 method.", call. = FALSE)
  }
  is_rct <- method == "rct_only"
  is_op <- method %in% c("support", "matching")
  M <- int(config$M, "M")
  if (is.na(M) || M < 1L) stop("A completed Aim 1 record requires M > 0.", call. = FALSE)
  p <- method_result$plan
  im <- method_result$implementation
  a <- method_result$analysis
  trial <- method_result$outcomes$trial
  if (!is.list(im) || !is.list(a) || !is.data.frame(trial) ||
      !all(c("id", "arm") %in% names(trial)) || anyNA(trial$id) ||
      anyDuplicated(trial$id) || !is.character(trial$arm) || anyNA(trial$arm) ||
      any(!trial$arm %in% c("E", "CC"))) {
    stop("A completed method requires outcome trial data, implementation and analysis.",
         call. = FALSE)
  }
  if (!is_rct && !is.list(p)) stop("EC methods require their actual planning result.", call. = FALSE)
  op <- im$operation
  n_e <- as.integer(sum(trial$arm == "E"))
  n_cc <- as.integer(sum(trial$arm == "CC"))
  n_cc_plan <- if (is_rct) M else int(p$n_cc_plan, "n_cc_plan")
  n_cc_target <- if (is_rct) M else int(first(im$n_cc_final, op$n_cc_final,
    if (method == "planning_only") n_cc_plan else NULL), "n_cc_target_final")
  if (anyNA(c(n_cc_plan, n_cc_target)) || n_cc_plan < 1L || n_cc_plan > M ||
      n_cc_target < n_cc_plan || n_cc_target > config$n_cc_cap ||
      n_e != M || n_cc != n_cc_target) {
    stop("Completed Aim 1 recruitment differs from the immutable targets.", call. = FALSE)
  }
  if (method == "planning_only" && n_cc_target != n_cc_plan) {
    stop("Planning-only recruitment must retain its initial CC commitment.", call. = FALSE)
  }
  if (!is_rct && (!is.data.frame(im$locked_ec) || !"id" %in% names(im$locked_ec) ||
      anyNA(im$locked_ec$id) || anyDuplicated(im$locked_ec$id))) {
    stop("EC methods require their actual unique locked EC IDs.", call. = FALSE)
  }
  locked_ids <- if (is_rct) character() else im$locked_ec$id
  if (!is.null(a$locked_ids) && !identical(a$locked_ids, locked_ids)) {
    stop("Final analysis locked IDs differ from the implementation.", call. = FALSE)
  }
  if (is_rct && !is.null(im$locked_ec) && nrow(im$locked_ec)) {
    stop("Randomized-only analysis cannot contain locked ECs.", call. = FALSE)
  }
  planning_ess <- if (is_rct) NA_real_ else num(p$planning_ess, "planning_ess")
  planning_credit <- if (is_rct) NA_real_ else num(p$ec_credit, "planning_ec_credit")
  planning_status <- if (is_rct) "not_applicable" else chr(p$status, "planning_status")
  op_ess <- if (is_op) num(op$ess, "ess_op") else NA_real_
  op_credit <- if (is_op) num(op$ec_credit, "operational_ec_credit") else NA_real_
  lock_ess <- if (is_rct) NA_real_ else num(first(im$ess_lock,
    if (is_op) op$ess else NULL), "ess_lock")
  lock_credit <- if (is_rct) NA_real_ else num(first(im$lock_ec_credit,
    if (is_op) op$ec_credit else NULL), "lock_ec_credit")
  checkpoint <- if (is_op) int(im$allocation$trigger_index, "checkpoint_index") else NA_integer_
  op_e <- if (is_op) int(op$n_e, "n_e_op") else NA_integer_
  op_cc <- if (is_op) int(op$n_cc, "n_cc_op") else NA_integer_
  threshold_e <- if (is_op) int(im$allocation$threshold_e, "threshold_e") else NA_integer_
  threshold_cc <- if (is_op) int(im$allocation$threshold_cc, "threshold_cc") else NA_integer_
  if (is_op && (anyNA(c(checkpoint, op_e, op_cc, threshold_e, threshold_cc)) ||
      checkpoint != op_e + op_cc || op_e < threshold_e || op_cc < threshold_cc)) {
    stop("Operational method record is missing its observed checkpoint counts.", call. = FALSE)
  }
  branch <- chr(a$analysis_branch, "analysis_branch")
  status <- chr(a$analysis_status, "analysis_status")
  ci_available <- flag(a$ci_available, "ci_available")
  phi2 <- int(a$phi2, "phi2")
  if (anyNA(c(branch, status)) || !branch %in% c("hybrid", "cc_only") ||
      is.na(ci_available) || is.na(phi2) || !phi2 %in% 0:1 ||
      (ci_available && status != branch) ||
      (!ci_available && (status != "no_valid_inference" || phi2 != 0L))) {
    stop("Completed analysis has an inconsistent inference/decision status.", call. = FALSE)
  }
  if (is_rct && branch != "cc_only") stop("RCT must use randomized-only inference.", call. = FALSE)
  estimate <- num(a$estimate, "ate")
  se <- num(a$se, "se")
  lower <- num(a$ci_lower, "ci_lower")
  upper <- num(a$ci_upper, "ci_upper")
  # Historical analysis objects stored the decision-aligned interval without a level.
  ci_level <- num(first(a$ci_level, 1 - 2 * config$alpha_star), "ci_level")
  if (is.na(ci_level) || ci_level <= 0 || ci_level >= 1 ||
      (identical(plan$test_only, FALSE) && ci_level != .95)) {
    stop("Invalid primary CI level for the Aim 1 record.", call. = FALSE)
  }
  half_width_90 <- if (ci_available) stats::qnorm(.95) * se else NA_real_
  lower_90 <- num(first(a$ci90_lower, estimate - half_width_90), "ci90_lower")
  upper_90 <- num(first(a$ci90_upper, estimate + half_width_90), "ci90_upper")
  p_one_sided <- num(a$p_one_sided, "p_one_sided")
  if (ci_available && (anyNA(c(estimate, se, lower, upper, lower_90, upper_90, p_one_sided)) ||
      se <= 0 || lower > upper || lower_90 > upper_90 || p_one_sided < 0 || p_one_sided > 1)) {
    stop("Valid-CI analysis is missing valid inference values.", call. = FALSE)
  }
  if (!ci_available && any(!is.na(c(se, lower, upper, lower_90, upper_90, p_one_sided)))) {
    stop("No-valid-inference result must not expose partial inference values.", call. = FALSE)
  }
  final_ess <- if (is_rct || branch == "cc_only") NA_real_ else num(a$ess_final, "final_ec_ess")
  if (branch == "hybrid" && (is.na(final_ess) || final_ess < 0)) {
    stop("Hybrid analysis requires defined nonnegative final EC ESS.", call. = FALSE)
  }
  truth <- task$truth
  true_c <- num(first(truth$stage2_p_c, truth$p0), "true_p_c")
  true_e <- num(first(truth$stage2_p_e, truth$p1), "true_p_e")
  true_ate <- num(first(truth$stage2_ate, truth$tau), "true_ate")
  delta_ok <- is_op && !is.na(planning_ess) && !is.na(op_ess)
  delta <- if (delta_ok) op_ess - planning_ess else NA_real_
  draws <- if (is_rct) NULL else p$draws
  generated <- available <- NA_integer_
  if (is.data.frame(draws)) {
    if (all(c("state", "available") %in% names(draws))) {
      generated <- as.integer(sum(draws$state != "not_generated"))
      available <- as.integer(sum(draws$available))
    }
  }
  boot_count <- function(branch_name, valid_only = FALSE) {
    boot <- a$bootstrap
    if (is.null(boot)) return(NA_integer_)
    if (!is.data.frame(boot) || !all(c("branch", "valid") %in% names(boot)) ||
        anyNA(boot$branch) || anyNA(boot$valid)) {
      stop("Bootstrap trace is malformed.", call. = FALSE)
    }
    as.integer(sum(boot$branch == branch_name & if (valid_only) boot$valid else TRUE))
  }
  runtime <- num(elapsed, "elapsed")
  if (is.na(runtime) || runtime < 0) stop("Runtime must be observed and nonnegative.", call. = FALSE)
  screened <- first(im$screened_ids, op$screened_ids)
  eligible <- if (is_rct) NA else flag(first(im$ec_eligible, op$ec_eligible), "ec_eligible")
  handoff <- plan$validation_handoff
  sensitivity <- chr(plan$spec$sensitivity, "sensitivity")
  baseline_profile <- plan$spec$settings[[task$setting_id]]$baseline_profile
  if (is.null(baseline_profile)) baseline_profile <- "stable"
  row <- list(
    plan_id = chr(plan$plan_id, "plan_id"), task_id = chr(task$task_id, "task_id"),
    packet_id = chr(task$packet_id, "packet_id"), setting_id = chr(task$setting_id, "setting_id"),
    conduct_id = chr(task$conduct_id, "conduct_id"),
    scenario_id = chr(task$scenario_id, "scenario_id"),
    replicate_id = int(task$replicate_id, "replicate_id"), lambda = num(task$lambda, "lambda"),
    baseline_profile = baseline_profile, sensitivity = sensitivity,
    method = method, manuscript_commit = chr(first(plan$source$manuscript_commit,
      config$manuscript_commit), "manuscript_commit"),
    n_S = int(config$n_S, "n_S"), x = int(config$x, "x"), M = M,
    n_H = int(config$n_H, "n_H"), B = int(config$B, "B"), B_boot = int(config$B_boot, "B_boot"),
    alpha_star = num(config$alpha_star, "alpha_star"),
    run_type = chr(first(config$run_type, "aim1_fixed_input_debug"), "run_type"),
    test_only = flag(first(plan$test_only, TRUE), "test_only"),
    M_source = chr(first(plan$M_source, plan$spec$M_source, "supplied_debug"), "M_source"),
    calibration_status = chr(first(plan$calibration_status, "not_calibrated"), "calibration_status"),
    validation_status = chr(first(plan$validation_status, "not_performed"), "validation_status"),
    validation_id = chr(handoff$validation_id, "validation_id"),
    frozen_design_id = chr(handoff$frozen_design_id, "frozen_design_id"),
    calibration_id = chr(handoff$calibration_id, "calibration_id"),
    rule_id = chr(handoff$rule_id, "rule_id"),
    execution_status = "completed",
    runtime_seconds = runtime, audit_path = chr(audit_path, "audit_path"),
    audit_hash = chr(audit_hash, "audit_hash"),
    planning_applicable = !is_rct, planning_status = planning_status,
    planning_reason = if (is_rct) NA_character_ else reason(p$reason, "planning_reason"),
    planning_ess = planning_ess, planning_ec_credit = planning_credit,
    n_cc_plan = n_cc_plan, initial_e_allocation_pct = 100 * M / (M + n_cc_plan),
    prediction_draws_requested = if (is_rct) NA_integer_ else int(config$B, "B"),
    prediction_draws_generated = generated, prediction_ess_available = available,
    checkpoint_applicable = is_op, checkpoint_index = checkpoint,
    threshold_e = threshold_e, threshold_cc = threshold_cc,
    n_e_op = op_e, n_cc_op = op_cc,
    overshoot_e = if (is_op) op_e - threshold_e else NA_integer_,
    overshoot_cc = if (is_op) op_cc - threshold_cc else NA_integer_,
    lock_stage = if (is_rct) "not_applicable" else if (is_op) "operational_checkpoint" else "end_recruitment",
    lock_index = if (is_rct) NA_integer_ else if (is_op) checkpoint else as.integer(nrow(trial)),
    n_e_lock = if (is_rct) NA_integer_ else if (is_op) op_e else n_e,
    n_cc_lock = if (is_rct) NA_integer_ else if (is_op) op_cc else n_cc,
    n_screened_ec = if (is_rct || is.null(screened)) NA_integer_ else as.integer(length(screened)),
    n_locked_ec = as.integer(length(locked_ids)), ec_eligible = eligible,
    lock_status = if (is_rct) "not_applicable" else chr(first(im$lock_status, op$status), "lock_status"),
    ess_lock = lock_ess, lock_ec_credit = lock_credit,
    operational_applicable = is_op,
    operational_status = if (is_op) chr(op$status, "operational_status") else "not_applicable",
    ess_op = op_ess, operational_ec_credit = op_credit, delta_ess = delta,
    delta_ess_evaluable = delta_ok, ess_below_plan = if (delta_ok) delta < 0 else NA,
    recruitment_evaluable = TRUE,
    n_cc_required = if (is_op) int(op$n_cc_req, "n_cc_required") else NA_integer_,
    n_cc_target_final = n_cc_target, n_e_final = n_e, n_cc_final = n_cc,
    N2 = as.integer(nrow(trial)), topup_applicable = !is_rct,
    topup_occurred = if (is_rct) NA else n_cc_target > n_cc_plan,
    topup_count = if (is_rct) NA_integer_ else n_cc_target - n_cc_plan,
    remaining_cc_at_lock = if (is_op) n_cc_target - op_cc else NA_integer_,
    saved_n_vs_rct = as.integer(2L * M - nrow(trial)),
    saving_pct_vs_rct = 100 * (1 - nrow(trial) / (2 * M)),
    true_p_e = true_e, true_p_c = true_c, true_ate = true_ate,
    ate = estimate, estimate_available = !is.na(estimate),
    estimation_error = if (!is.na(estimate) && !is.na(true_ate)) estimate - true_ate else NA_real_,
    se = se, se_available = !is.na(se) && se > 0,
    ci_lower = lower, ci_upper = upper,
    ci_level = ci_level, ci_available = ci_available,
    ci_covers_truth = if (ci_available && !is.na(true_ate)) lower <= true_ate && upper >= true_ate else NA,
    ci90_lower = lower_90, ci90_upper = upper_90,
    ci90_covers_truth = if (ci_available && !is.na(true_ate)) lower_90 <= true_ate && upper_90 >= true_ate else NA,
    p_one_sided = p_one_sided, phi2 = phi2, decision_known = TRUE,
    decision_state = if (!ci_available) "known_no_valid_inference" else if (phi2 == 1L) "known_positive" else "known_non_rejection",
    analysis_branch = branch, analysis_status = status,
    final_ec_ess = final_ess,
    final_ec_ess_status = if (is_rct) "not_applicable_no_ec_by_design" else if (branch == "cc_only") "not_used_cc_only" else "used_hybrid",
    final_cc_only = branch == "cc_only",
    final_fallback_used = !is_rct && branch == "cc_only",
    fallback_reason = reason(a$fallback_reason, "fallback_reason"),
    hybrid_boot_attempted = boot_count("hybrid"), hybrid_boot_valid = boot_count("hybrid", TRUE),
    cc_boot_attempted = boot_count("cc_only"), cc_boot_valid = boot_count("cc_only", TRUE),
    data_or_software_error = FALSE, unresolved = FALSE)
  as.data.frame(row, stringsAsFactors = FALSE, optional = TRUE)
}
