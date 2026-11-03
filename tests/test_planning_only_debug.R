# Read-only acceptance checks for the one saved planning-only debug pair.
# Usage: Rscript tests/test_planning_only_debug.R <run_id>
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || !grepl("^[A-Za-z0-9_-]+$", args[[1L]])) {
  stop("Supply one planning-only debug run ID.")
}

root <- file.path("results", "planning_only_debug", args[[1L]])
original_path <- "results/batch8_pilot/20261027_batch8/stage2/packet01__H1__B100.rds"
original_md5 <- "8c3bf58647c6c200735b38b72bfe374e"
read_table <- function(name, ...) utils::read.csv(file.path(root, paste0(name, ".csv")), ...)
equal <- function(actual, expected, tol = 1e-10) {
  isTRUE(all.equal(actual, expected, tolerance = tol, check.attributes = FALSE))
}
rng_snapshot <- function() {
  list(kind = RNGkind(), seed = get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
}
before <- rng_snapshot()
checks <- 0L
check <- function(label, ...) {
  tryCatch(stopifnot(...), error = function(e) stop(label, " — ", conditionMessage(e), call. = FALSE))
  checks <<- checks + 1L
}

main <- readRDS(original_path)$value
result <- readRDS(file.path(root, "result.rds"))
plan <- readRDS(file.path(root, "run_plan.rds"))
config <- plan$config
check("Frozen input and plan", identical(unname(tools::md5sum(original_path)), original_md5),
      identical(plan$input_md5, original_md5), identical(plan, result$provenance),
      isTRUE(plan$test_only),
      identical(serialize(main$plan, NULL), serialize(result$original_plan, NULL)),
      config$x == 41L, config$M == 140L, config$n_S == 68L, config$n_H == 230L,
      config$scenario == "H1", config$B == 100L, config$B_boot == 100L,
      config$alpha_star == .05, plan$n_cc_plan == 59L,
      equal(plan$planning_ess, 81.9071394631525))

labels <- main$implementation$allocation$initial
trial <- result$outcomes$trial
history <- result$outcomes$historical
cols <- c("id", config$covariates)
check("Initial sequence and patient baselines", identical(plan$initial_allocation, labels),
      length(labels) == 199L, sum(labels == "E") == 140L, sum(labels == "CC") == 59L,
      identical(result$baseline_trial$arm, labels), identical(trial$arm, labels),
      identical(result$baseline_trial[cols], main$data$trial_candidates[seq_along(labels), cols]),
      identical(result$baseline_trial[cols], trial[cols]),
      identical(result$baseline_historical[cols], main$data$historical[cols]),
      identical(result$baseline_historical[cols], history[cols]),
      !"Y" %in% names(result$baseline_trial), !"Y" %in% names(result$baseline_historical),
      !"Y" %in% names(result$lock$locked_ec))

old_trial <- main$outcomes$trial[match(trial$id, main$outcomes$trial$id), ]
old_history <- main$outcomes$historical[match(history$id, main$outcomes$historical$id), ]
changed <- trial$arm != old_trial$arm
pair <- result$outcomes$pairing
pair_trial <- pair[pair$cohort == "randomized", ]
pair_history <- pair[pair$cohort == "historical", ]
check("Trial outcomes paired by ID and arm", identical(trial$id, old_trial$id),
      !any(changed[seq_len(102L)]), sum(changed) == 38L, sum(!changed) == 161L,
      sum(changed & labels == "E") == 19L, sum(changed & labels == "CC") == 19L,
      all(trial$Y %in% 0:1), identical(trial$Y[!changed], old_trial$Y[!changed]),
      identical(pair_trial$id, trial$id), identical(pair_trial$main_arm, old_trial$arm),
      identical(pair_trial$planning_only_arm, labels), identical(pair_trial$changed_arm, changed),
      identical(pair_trial$Y, trial$Y),
      all(pair_trial$outcome_source[changed] == "new_H1_draw"),
      all(pair_trial$outcome_source[!changed] == "reused_same_id_and_arm"))
check("Historical outcomes paired by ID", nrow(history) == 230L, identical(history$id, old_history$id),
      identical(history$Y, old_history$Y), identical(pair_history$id, history$id),
      identical(pair_history$Y, history$Y), all(pair_history$outcome_source == "reused_historical_by_id"),
      equal(read_table("outcome_pairing", na.strings = ""), pair))

events <- result$events
find_event <- function(stage, event) {
  where <- which(vapply(events, function(x) identical(x$stage, stage) && identical(x$event, event), logical(1L)))
  stopifnot(length(where) == 1L)
  where
}
order <- c(find_event("planning_only_recruitment", "enrollment_completed"),
           find_event("planning_only_lock", "ec_screened"),
           find_event("planning_only_lock", "ec_locked"),
           find_event("planning_only_final_review", "fixed_before_outcome_pairing"),
           find_event("planning_only_outcomes", "outcomes_paired_after_lock"))
check("Outcome-blind sequence", all(diff(order) > 0L),
      identical(events[[order[[1L]]]]$details$interim_reassessment, FALSE),
      all(vapply(events[order[1:3]], function(x) identical(x$details$outcome_information_used, FALSE), logical(1L))),
      isTRUE(result$lock$review$outcome_blind), isTRUE(result$final_review$outcome_blind))

old_ids <- main$implementation$locked_ec$id
new_ids <- result$lock$locked_ec$id
member <- result$membership
external <- result$locked_outcomes
lock_weights <- result$lock$weights$weights
check("EC lock membership and ESS", length(old_ids) == 102L, length(new_ids) == 105L,
      !anyDuplicated(new_ids), length(intersect(old_ids, new_ids)) == 102L,
      identical(setdiff(new_ids, old_ids), c("H_0034", "H_0095", "H_0207")),
      identical(events[[order[[2L]]]]$details$ids, new_ids),
      identical(events[[order[[3L]]]]$details$ids, new_ids),
      identical(result$lock$review$reviewed_ids, new_ids), identical(result$final_review$reviewed_ids, new_ids),
      identical(external, history[match(new_ids, history$id), , drop = FALSE]),
      identical(result$lock$weights$ids, new_ids), isTRUE(result$lock$eligible),
      equal(result$lock$radius, .3324233315633376),
      equal(result$lock$ess, 79.59826388445535), equal(sum(lock_weights)^2 / sum(lock_weights^2), result$lock$ess),
      identical(member$main_locked, member$id %in% old_ids),
      identical(member$planning_only_locked, member$id %in% new_ids),
      equal(read_table("locked_ec_membership"), member))

analysis <- result$analysis
w <- analysis$weights$weight
ess <- sum(w)^2 / sum(w^2)
omega <- min(ess / (59L + ess), 1 - config$rho_min)
ate <- mean(trial$Y[labels == "E"]) -
  ((1 - omega) * mean(trial$Y[labels == "CC"]) + omega * sum(w * external$Y) / sum(w))
check("Final weights and independent ATE", identical(analysis$locked_ids, new_ids),
      identical(analysis$weights$id, new_ids), all(is.finite(w) & w > 0),
      equal(ess, 96.1710286414549), equal(ess, analysis$ess_final),
      equal(omega, analysis$omega_ec), equal(ate, analysis$estimate),
      equal(read_table("final_weights"), analysis$weights))

draws <- analysis$bootstrap
indices <- analysis$bootstrap_indices$hybrid
sizes <- c(E = 140L, CC = 59L, EC = 105L)
valid_indices <- function(index) {
  identical(names(index), names(sizes)) && identical(lengths(index), sizes) &&
    all(vapply(names(sizes), function(arm) all(index[[arm]] %in% seq_len(sizes[[arm]])), logical(1L)))
}
check("Saved bootstrap samples and numerical inference", analysis$analysis_branch == "hybrid",
      nrow(draws) == 100L, identical(draws$draw, seq_len(100L)), all(draws$valid),
      all(draws$branch == "hybrid"), all(is.finite(draws$estimate)), length(indices) == 100L,
      !length(analysis$bootstrap_indices$cc_only), all(vapply(indices, valid_indices, logical(1L))),
      any(vapply(indices, function(index) anyDuplicated(index$EC) > 0L, logical(1L))),
      equal(read_table("bootstrap_draws", colClasses = c(reason = "character")), draws))
se <- stats::sd(draws$estimate)
critical <- stats::qnorm(1 - config$alpha_star)
check("Independent inference from saved estimates", equal(se, analysis$se),
      equal(ate + c(-1, 1) * critical * se, c(analysis$ci_lower, analysis$ci_upper)),
      equal(stats::pnorm(ate / se, lower.tail = FALSE), analysis$p_one_sided),
      identical(as.integer(ate / se > critical), analysis$phi2))

comparison <- read_table("comparison")
rng_csv <- read_table("rng_streams")
check("Two reported paths and distinct registered streams", equal(comparison, result$comparison),
      identical(comparison$lock_e, c(70L, 140L)), identical(comparison$lock_cc, c(32L, 59L)),
      identical(comparison$final_e, rep(140L, 2L)), identical(comparison$final_cc, rep(59L, 2L)),
      equal(comparison$ate, c(main$analysis$estimate, ate)),
      identical(rng_csv$component, names(plan$streams)),
      identical(rng_csv$rng_state, unname(vapply(plan$streams, paste, character(1L), collapse = ":"))),
      !anyDuplicated(rng_csv$rng_state),
      !any(rng_csv$rng_state %in% vapply(main$streams, paste, character(1L), collapse = ":")))
check("Verifier has no RNG side effects", identical(before, rng_snapshot()))
cat("Planning-only saved audit checks passed:", checks, "groups. No simulation or RNG calls.\n")
