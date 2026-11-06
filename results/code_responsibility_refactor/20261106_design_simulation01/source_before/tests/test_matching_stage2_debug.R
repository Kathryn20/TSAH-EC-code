# Read-only verification of the saved Matching debug pair. No engine or RNG calls.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || !grepl("^[A-Za-z0-9_-]+$", args[[1L]])) stop("Supply one Matching run ID.")
root <- file.path("results", "matching_stage2_debug", args[[1L]])
batch8 <- "results/batch8_pilot/20261027_batch8"
paths <- file.path(batch8, c("stage2/packet01__H1__B100.rds",
  "source_banks/packet01__working__prediction01.rds"))
md5 <- c("8c3bf58647c6c200735b38b72bfe374e", "73ae56776d4ca01d05b4ee09ee15e198")
original_rng <- list(kind = RNGkind(), seed = get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
main <- readRDS(paths[1L])$value
bank <- readRDS(paths[2L])$value
result <- readRDS(file.path(root, "result.rds"))
plan <- readRDS(file.path(root, "run_plan.rds"))
config <- plan$config
check_count <- 0L
check <- function(label, ...) {
  tryCatch(stopifnot(...), error = function(e) stop(label, " — ", conditionMessage(e), call. = FALSE))
  check_count <<- check_count + 1L
}
equal <- function(a, b) isTRUE(all.equal(a, b, tolerance = 1e-10, check.attributes = FALSE))
check("Frozen audit and original Normal draw bank", identical(unname(tools::md5sum(paths)), md5),
  identical(plan$inputs$md5, md5), identical(plan, result$provenance), isTRUE(plan$test_only),
  identical(result$baselines, main$data[c("stage1", "historical", "trial_candidates")]),
  identical(serialize(result$plan$fit, NULL), serialize(bank$fit, NULL)),
  identical(result$plan$score_radius, bank$score_radius),
  identical(result$plan$predictive_scores, bank$predictive_scores[seq_len(100L)]),
  identical(result$plan$predictive_scores, main$plan$predictive_scores),
  all(lengths(result$plan$predictive_scores) == 140L),
  all(c(config$n_S, config$x, config$M, config$n_H, config$B, config$B_boot, config$alpha_star) ==
    c(68L, 41L, 140L, 230L, 100L, 100L, .05)), config$scenario == "H1")

score <- function(fit, data) {
  x <- as.matrix(data[config$covariates])
  unname(drop(cbind(1, sweep(sweep(x, 2L, fit$center, "-"), 2L, fit$scale, "/")) %*%
    fit$model$coefficients))
}
independent_match <- function(ref, hist, ids, radius) {
  ordered <- order(ids, method = "radix")
  d <- abs(outer(hist[ordered], ref, "-"))
  j <- max.col(-t(d), ties.method = "first")
  distances <- d[cbind(j, seq_along(ref))]
  rows <- ordered[j]
  rows[distances > radius] <- NA_integer_
  distances[is.na(rows)] <- NA_real_
  list(index = sort(unique(rows[!is.na(rows)])), ids = ids[rows], distances = distances)
}
independent_weights <- function(z) {
  if (!length(z)) return(list(weights = numeric(), ess = 0))
  raw <- exp(z)
  b <- stats::quantile(raw, c(.01, .99), type = config$quantile_type, names = FALSE)
  w <- pmin(pmax(raw, b[1L]), b[2L])
  list(weights = w, ess = sum(w)^2 / sum(w^2))
}
verify_matches <- function(ref, hist, ids, radius, matches, selected_ids, weights) {
  m <- independent_match(ref, hist, ids, radius)
  w <- independent_weights(hist[m$index])
  stopifnot(identical(matches$reference_index, seq_along(ref)),
    identical(matches$reference_score, ref), identical(matches$historical_id, m$ids),
    equal(matches$distance, m$distances), identical(selected_ids, ids[m$index]),
    equal(weights$weights, w$weights))
  w$ess
}
history <- result$baselines$historical
z_history <- score(bank$fit, history)
draw_ess <- vapply(seq_len(100L), function(j) {
  verify_matches(result$plan$predictive_scores[[j]], z_history, history$id, bank$score_radius,
    result$plan$matches[[j]], result$plan$draw_ids[[j]], result$plan$draw_weights[[j]])
}, numeric(1L))
plan_ess <- stats::median(draw_ess)
floor_cc <- ceiling(config$rho_min * config$M)
plan_cc <- max(floor_cc, ceiling(config$M - plan_ess))
check("Independent all-draw Matching, weights and CC plan",
  all(result$plan$draws$available), equal(draw_ess, result$plan$draws$ess),
  identical(lengths(result$plan$draw_ids), result$plan$draws$n_ec_unique),
  equal(plan_ess, 53.539245167363106), equal(plan_ess, result$plan$planning_ess),
  plan_cc == 87L, plan_cc == result$plan$n_cc_plan)

i <- result$implementation
op <- i$operation
a <- i$allocation
initial <- a$initial
n_e <- cumsum(initial == "E")
n_cc <- cumsum(initial == "CC")
threshold_e <- ceiling(config$kappa * config$M)
threshold_cc <- ceiling(config$kappa * plan_cc)
trigger <- which(n_e >= threshold_e & n_cc >= threshold_cc)[1L]
candidates <- result$baselines$trial_candidates
check("Actual initial allocation and first simultaneous checkpoint",
  length(initial) == config$M + plan_cc, sum(initial == "E") == config$M,
  sum(initial == "CC") == plan_cc, trigger == a$trigger_index,
  threshold_e == a$threshold_e, threshold_cc == a$threshold_cc,
  n_e[trigger] == op$n_e, n_cc[trigger] == op$n_cc,
  identical(initial[seq_len(trigger)], a$initial_used),
  identical(a$initial_used, i$trial$arm[seq_len(trigger)]),
  identical(i$trial$id, candidates$id[seq_len(nrow(i$trial))]))

accrued <- i$trial[seq_len(trigger), , drop = FALSE]
z_accrued <- score(op$fit, accrued)
z_operational_history <- score(op$fit, history)
df <- c(length(z_accrued), length(z_operational_history)) - 1L
radius <- .2 * sqrt(sum(df * c(stats::var(z_accrued), stats::var(z_operational_history))) / sum(df))
checkpoint_matches <- i$checkpoint_matching$matches
locked_ids <- i$locked_ec$id
op_ess <- verify_matches(z_accrued, z_operational_history, history$id, radius,
  checkpoint_matches, locked_ids, op$weights)
required <- max(floor_cc, ceiling(config$M - op_ess))
cc_final <- min(config$n_cc_cap, max(n_cc[trigger], plan_cc, required))
check("Independent checkpoint Matching, locked IDs, ESS and capped top-up",
  identical(accrued$id, checkpoint_matches$reference_id), equal(radius, i$checkpoint_radius),
  !anyDuplicated(locked_ids), identical(locked_ids, op$screened_ids), isTRUE(i$ec_eligible),
  identical(op$review_record$reviewed_ids, locked_ids), equal(op_ess, op$ess),
  required == op$n_cc_req, cc_final == op$n_cc_final,
  identical(i$trial$arm, a$full), sum(i$trial$arm == "E") == config$M,
  sum(i$trial$arm == "CC") == cc_final,
  sum(a$resumed == "E") == config$M - n_e[trigger],
  sum(a$resumed == "CC") == cc_final - n_cc[trigger])

trial <- result$outcomes$trial
history_y <- result$outcomes$historical
locked <- result$locked_outcomes
original <- main$outcomes$trial[match(trial$id, main$outcomes$trial$id), ]
old_history <- main$outcomes$historical[match(history_y$id, main$outcomes$historical$id), ]
reused <- !is.na(original$id) & trial$arm == original$arm
sources <- ifelse(reused, "reused_same_id_and_arm",
  ifelse(is.na(original$id), "new_H1_new_id", "new_H1_changed_arm"))
pair <- result$outcomes$pairing
trial_pair <- pair[pair$cohort == "randomized", ]
history_pair <- pair[pair$cohort == "historical", ]
check("Actual same-ID same-arm reuse and locked historical outcomes",
  identical(trial$arm, i$trial$arm), identical(trial$id, i$trial$id), all(trial$Y %in% 0:1),
  identical(trial$Y[reused], original$Y[reused]), identical(trial_pair$id, trial$id),
  identical(trial_pair$main_arm, original$arm), identical(trial_pair$matching_arm, trial$arm),
  identical(trial_pair$outcome_source, sources), identical(trial_pair$Y, trial$Y),
  identical(history_y$id, old_history$id), identical(history_y$Y, old_history$Y),
  identical(history_pair$id, history_y$id), identical(history_pair$Y, history_y$Y),
  all(history_pair$outcome_source == "reused_historical_by_id"),
  identical(locked, history_y[match(locked_ids, history_y$id), , drop = FALSE]))

events <- result$events
event_index <- function(stage, event) {
  found <- which(vapply(events, function(x) identical(x$stage, stage) && identical(x$event, event), logical(1L)))
  stopifnot(length(found) == 1L)
  found
}
order <- c(event_index("implementation", "initial_allocation_created"),
  event_index("operational", "trigger_reached"), event_index("operational", "ec_screened"),
  event_index("operational", "ec_locked"), event_index("operational", "cc_target_confirmed"),
  event_index("implementation", "enrollment_completed"),
  event_index("matching_final_review", "fixed_before_outcome_pairing"),
  event_index("matching_outcomes", "outcomes_paired_after_lock"),
  event_index("final_analysis", "locked_final_inputs_verified"))
check("Outcome-blind lock, completion, outcomes and final analysis ordering",
  all(diff(order) > 0L), !"Y" %in% names(i$trial), !"Y" %in% names(i$locked_ec),
  all(vapply(events[order[2:4]], function(x) identical(x$details$outcome_information_used, FALSE), logical(1L))),
  isTRUE(op$review_record$outcome_blind), isTRUE(result$final_review$outcome_blind),
  identical(result$final_review$reviewed_ids, locked_ids))

analysis <- result$analysis
final_w <- independent_weights(score(analysis$fit, locked))
ess <- final_w$ess
omega <- min(ess / (cc_final + ess), 1 - config$rho_min)
ate <- mean(trial$Y[trial$arm == "E"]) -
  ((1 - omega) * mean(trial$Y[trial$arm == "CC"]) + omega * sum(final_w$weights * locked$Y) / sum(final_w$weights))
check("Independent final weights, ESS and ATE", analysis$analysis_branch == "hybrid",
  identical(analysis$locked_ids, locked_ids), identical(analysis$weights$id, locked_ids),
  equal(final_w$weights, analysis$weights$weight), equal(ess, analysis$ess_final),
  equal(omega, analysis$omega_ec), equal(ate, analysis$estimate))

draws <- analysis$bootstrap
indices <- analysis$bootstrap_indices$hybrid
sizes <- c(E = config$M, CC = cc_final, EC = length(locked_ids))
valid_indices <- function(index) {
  equal(lengths(index), sizes) && identical(names(index), names(sizes)) &&
    all(vapply(names(sizes), function(g) all(index[[g]] %in% seq_len(sizes[[g]])), logical(1L)))
}
se <- stats::sd(draws$estimate)
crit <- stats::qnorm(1 - config$alpha_star)
check("Bootstrap sizes and Wald inference", nrow(draws) == 100L, all(draws$valid),
  all(draws$branch == "hybrid"), all(is.finite(draws$estimate)), length(indices) == 100L,
  !length(analysis$bootstrap_indices$cc_only), all(vapply(indices, valid_indices, logical(1L))),
  any(vapply(indices, function(index) anyDuplicated(index$EC) > 0L, logical(1L))),
  equal(se, analysis$se),
  equal(ate + c(-1, 1) * crit * se, c(analysis$ci_lower, analysis$ci_upper)),
  equal(stats::pnorm(ate / se, lower.tail = FALSE), analysis$p_one_sided),
  identical(as.integer(ate / se > crit), analysis$phi2))

membership <- result$membership
old_ids <- main$implementation$locked_ec$id
comparison <- utils::read.csv(file.path(root, "comparison.csv"))
rng <- utils::read.csv(file.path(root, "rng_streams.csv"))
state_key <- function(x) unname(vapply(x, paste, character(1L), collapse = ":"))
check("Pair comparison, membership and random stream lineage", equal(comparison, result$comparison),
  equal(comparison$ate, c(main$analysis$estimate, ate)),
  identical(membership$id, union(old_ids, locked_ids)),
  identical(membership$main_locked, membership$id %in% old_ids),
  identical(membership$matching_locked, membership$id %in% locked_ids),
  identical(plan$shared_streams, main$streams[c("allocation_initial", "allocation_remaining")]),
  identical(rng$component, names(c(plan$shared_streams, plan$new_streams))),
  identical(rng$rng_state, state_key(c(plan$shared_streams, plan$new_streams))),
  !any(state_key(plan$new_streams) %in% state_key(main$streams)),
  identical(original_rng, list(kind = RNGkind(), seed = get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE))))
cat("Matching saved audit passed", check_count, "verification groups without RNG or simulation.\n")
