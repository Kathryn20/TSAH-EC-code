# Read-only verification of an existing Aim 1 four-method debug audit.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || !grepl("^[A-Za-z0-9_-]+$", args[[1L]])) {
  stop("Supply one Aim 1 debug run ID.")
}
root <- file.path("results", "aim1_four_method_debug", args[[1L]])
methods <- c("support", "planning_only", "matching", "rct_only")
input_path <- paste0("results/batch8_pilot/20261027_batch8/stage2/",
                     "packet01__H1__B100.rds")
original <- readRDS(input_path)$value
config <- original$config
candidates <- original$data$trial_candidates
baseline_columns <- c("id", config$covariates)
rng_snapshot <- function() {
  list(kind = RNGkind(), seed = get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
}
rng_before <- rng_snapshot()
checks <- 0L
check <- function(label, ...) {
  tryCatch(stopifnot(...), error = function(e) {
    stop(label, " — ", conditionMessage(e), call. = FALSE)
  })
  checks <<- checks + 1L
}
equal <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-10, check.attributes = FALSE))
comparison <- utils::read.csv(file.path(root, "comparison.csv"))
index <- utils::read.csv(file.path(root, "audit_index.csv"))
plan <- readRDS(file.path(root, "run_plan.rds"))
status_text <- paste(readLines(file.path(root, "run_status.json")), collapse = "\n")
status_counts <- c(method_stage2_executions = 4L, independent_baseline_packets = 1L,
  new_baseline_packets = 0L, new_prediction_draws = 0L, complete_two_stage_trials = 0L,
  formal_simulation_executions = 0L, formal_calibration_executions = 0L,
  formal_validation_executions = 0L)
check("Complete fixed-input debug audit", nrow(comparison) == 4L,
  !anyDuplicated(comparison$method), setequal(comparison$method, methods),
  nrow(index) == 4L, !anyDuplicated(index$method), setequal(index$method, methods),
  grepl('"status"[[:space:]]*:[[:space:]]*"completed"', status_text),
  grepl('"test_only"[[:space:]]*:[[:space:]]*true', status_text),
  all(vapply(names(status_counts), function(name) {
    grepl(sprintf('"%s"[[:space:]]*:[[:space:]]*%d[[:space:]]*[,}]',
      name, status_counts[[name]]), status_text)
  }, logical(1L))),
  identical(unname(tools::md5sum(plan$inputs$path)),
    c("8c3bf58647c6c200735b38b72bfe374e", "73ae56776d4ca01d05b4ee09ee15e198")),
  identical(plan$config, config), identical(plan$methods$path, index$path),
  config$x == 41L, config$M == 140L, config$B == 100L,
  config$B_boot == 100L, config$alpha_star == .05, config$scenario == "H1")

paths <- index$path
paths[!file.exists(paths)] <- file.path(root, paths[!file.exists(paths)])
check("Audit index points to four intact records", !anyDuplicated(paths),
  all(file.exists(paths)), identical(unname(tools::md5sum(paths)), index$md5))
records <- setNames(lapply(paths, readRDS), index$method)
compare <- function(method) comparison[comparison$method == method, , drop = FALSE]
support <- records[["support"]]
check("Exact support replay against the original audit",
  identical(support$outcomes, original$outcomes),
  identical(support$implementation$allocation, original$implementation$allocation),
  identical(support$analysis$locked_ids, original$analysis$locked_ids),
  identical(support$analysis$bootstrap_indices, original$analysis$bootstrap_indices),
  identical(support$analysis$estimate, original$analysis$estimate))

for (method in methods) {
  result <- records[[method]]
  is_rct <- method == "rct_only"
  is_planning_only <- method == "planning_only"
  trial <- if (is_rct) result$trial else result$outcomes$trial
  locked <- if (is_rct) trial[FALSE, , drop = FALSE] else result$locked_outcomes
  analysis <- result$analysis
  row <- compare(method)
  e <- trial$Y[trial$arm == "E"]
  cc <- trial$Y[trial$arm == "CC"]
  check(paste(method, "shared Stage 2 baseline prefix and enrollment"),
    nrow(trial) <= nrow(candidates), !anyDuplicated(trial$id),
    all(trial$arm %in% c("E", "CC")), all(trial$Y %in% 0:1),
    identical(trial[baseline_columns],
              candidates[seq_len(nrow(trial)), baseline_columns, drop = FALSE]),
    length(e) == config$M, length(e) == row$final_e, length(cc) == row$final_cc,
    nrow(trial) == row$stage2_total, config$M - length(cc) == row$cc_saved_vs_rct,
    nrow(locked) == row$n_locked_ec, identical(locked$id, analysis$locked_ids))

  if (is_rct) {
    check("RCT uses 140:140 and no EC information", length(cc) == config$M,
      row$initial_cc == config$M, row$cc_saved_vs_rct == 0L, nrow(locked) == 0L,
      is.na(row$checkpoint_stage2_n), is.na(row$lock_stage2_n),
      is.na(row$planning_ess), is.na(row$lock_ess), is.na(row$final_ec_ess),
      analysis$analysis_branch == "cc_only", analysis$omega_ec == 0)
    original_trial <- original$outcomes$trial
    original_index <- match(trial$id, original_trial$id)
    original_arm <- original_trial$arm[original_index]
    present <- !is.na(original_index)
    reused <- present & trial$arm == original_arm
    pairing <- result$pairing
    check("RCT outcome pairing preserves ID and arm semantics",
      identical(pairing$id, trial$id), identical(pairing$rct_only_arm, trial$arm),
      identical(pairing$main_arm, original_arm), identical(pairing$Y, trial$Y),
      identical(trial$Y[reused], original_trial$Y[original_index[reused]]),
      identical(pairing$outcome_source, ifelse(reused, "reused_same_id_and_arm",
        ifelse(present, "new_H1_changed_arm", "new_H1_new_id"))))
  } else {
    hist <- result$outcomes$historical
    check(paste(method, "historical baseline and outcome lineage"),
      identical(hist[baseline_columns], original$outcomes$historical[baseline_columns]),
      identical(hist$Y, original$outcomes$historical$Y),
      identical(locked, hist[match(locked$id, hist$id), , drop = FALSE]))
    planning <- if (is_planning_only) result$original_plan else result$plan
    check(paste(method, "planning ESS and initial CC"),
      nrow(planning$draws) == config$B, all(planning$draws$available),
      equal(stats::median(planning$draws$ess), row$planning_ess),
      equal(planning$planning_ess, row$planning_ess),
      row$initial_cc == max(ceiling(config$rho_min * config$M),
                           ceiling(config$M - row$planning_ess)),
      row$initial_cc == planning$n_cc_plan)
    if (is_planning_only) {
      check("Planning-only retains initial CC and locks at full enrollment",
        is.na(row$checkpoint_stage2_n), row$lock_stage2_n == nrow(trial),
        row$final_cc == row$initial_cc, equal(row$lock_ess, result$lock$ess),
        identical(locked$id, result$lock$locked_ec$id))
    } else {
      imp <- result$implementation
      labels <- imp$allocation$initial
      n_e <- cumsum(labels == "E")
      n_cc <- cumsum(labels == "CC")
      checkpoint <- which(n_e >= ceiling(config$kappa * config$M) &
                         n_cc >= ceiling(config$kappa * row$initial_cc))[1L]
      required_cc <- max(ceiling(config$rho_min * config$M),
                         ceiling(config$M - imp$operation$ec_credit))
      check(paste(method, "first simultaneous checkpoint, EC lock and capped CC"),
        sum(labels == "E") == config$M, sum(labels == "CC") == row$initial_cc,
        checkpoint == row$checkpoint_stage2_n, checkpoint == row$lock_stage2_n,
        identical(labels[seq_len(checkpoint)], trial$arm[seq_len(checkpoint)]),
        equal(row$lock_ess, imp$operation$ess), identical(locked$id, imp$locked_ec$id),
        row$final_cc == min(config$n_cc_cap, max(n_cc[checkpoint], row$initial_cc, required_cc)))
    }
  }

  branch <- analysis$analysis_branch
  mu_control <- mean(cc)
  if (branch == "hybrid") {
    w <- analysis$weights$weight
    ess <- sum(w)^2 / sum(w^2)
    omega <- min(ess / (length(cc) + ess), 1 - config$rho_min)
    mu_control <- (1 - omega) * mean(cc) + omega * sum(w * locked$Y) / sum(w)
    check(paste(method, "final weights and EC ESS"), !is_rct,
      identical(analysis$weights$id, locked$id), length(w) == nrow(locked),
      all(is.finite(w) & w > 0), equal(ess, row$final_ec_ess),
      equal(ess, analysis$ess_final), equal(omega, analysis$omega_ec))
  } else {
    check(paste(method, "CC-only has no final EC contribution"), branch == "cc_only",
      nrow(analysis$weights) == 0L, analysis$omega_ec == 0,
      is.na(analysis$ess_final), is.na(row$final_ec_ess))
  }
  ate <- mean(e) - mu_control
  check(paste(method, "recomputed risk difference and analysis branch"),
    equal(ate, analysis$estimate), equal(ate, row$ate), identical(branch, row$analysis_branch),
    identical(analysis$analysis_status, row$analysis_status))

  if (isTRUE(analysis$ci_available)) {
    draws <- analysis$bootstrap[analysis$bootstrap$branch == branch, , drop = FALSE]
    idx <- analysis$bootstrap_indices[[branch]]
    valid <- function(i) length(i$E) == length(e) && length(i$CC) == length(cc) &&
      all(i$E %in% seq_along(e)) && all(i$CC %in% seq_along(cc)) &&
      if (branch == "hybrid") {
        length(i$EC) == nrow(locked) && all(i$EC %in% seq_len(nrow(locked)))
      } else !length(i$EC)
    check(paste(method, "complete bootstrap sample and indices"),
      nrow(draws) == config$B_boot, all(draws$valid), all(is.finite(draws$estimate)),
      length(idx) == config$B_boot, all(vapply(idx, valid, logical(1L))))
    if (branch == "cc_only") {
      independently <- vapply(idx, function(i) mean(e[i$E]) - mean(cc[i$CC]), numeric(1L))
      check(paste(method, "recomputed CC-only bootstrap estimates"),
        equal(independently, draws$estimate))
    }
    se <- stats::sd(draws$estimate)
    critical <- stats::qnorm(1 - config$alpha_star)
    ci <- ate + c(-1, 1) * critical * se
    p <- stats::pnorm(ate / se, lower.tail = FALSE)
    phi2 <- as.integer(ate / se > critical)
    check(paste(method, "independent SE, Wald interval and decision"),
      is.finite(se), se > 0, equal(se, analysis$se), equal(se, row$se),
      equal(ci, c(analysis$ci_lower, analysis$ci_upper)),
      equal(ci, c(row$ci_lower, row$ci_upper)), equal(p, analysis$p_one_sided),
      equal(p, row$p_one_sided), phi2 == analysis$phi2, phi2 == row$phi2)
  } else {
    check(paste(method, "terminal inference failure remains explicit"),
      identical(analysis$analysis_status, "no_valid_inference"),
      all(is.na(c(row$se, row$ci_lower, row$ci_upper, row$p_one_sided))), row$phi2 == 0L)
  }
}
check("Verifier preserved caller RNG state", identical(rng_before, rng_snapshot()))
cat("Aim 1 four-method saved audit passed", checks, "verification groups without RNG or simulation.\n")
