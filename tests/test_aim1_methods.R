# Isolated contract tests: hand-built baseline fixtures and mocked Source PS.
# No trial DGP, GLM/Firth, recruitment simulation or bootstrap is executed.
source("R/load_design.R")
source("R/design/matching_planning.R")
source("R/simulation/stage2_comparators.R")

expect_error <- function(expr, pattern) {
  e <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(e, "error"), grepl(pattern, conditionMessage(e), fixed = TRUE))
}
baseline <- function(ids) {
  n <- length(ids)
  data.frame(id = ids, X1 = rep(0, n), X2 = rep(0, n), X3 = rep(1, n),
    X4 = rep(-5, n), X5 = rep(0, n), X6 = rep(0, n))
}
cfg <- prototype_config()
cfg$n_S <- 4L; cfg$x <- 2L; cfg$r_L <- 1L; cfg$r_U <- 3L
cfg$M <- cfg$n_cc_cap <- 3L; cfg$n_H <- 2L; cfg$B <- 3L
s1 <- baseline(paste0("S", 1:4))
hist <- baseline(c("H1", "H2"))
candidates <- baseline(paste0("T", 1:6))
streams <- make_prototype_streams(12345L)
mock <- new.env(parent = .GlobalEnv)
mock$fit_prototype_source <- function(...) structure(list(), class = "prototype_source_fit")
mock$prototype_source_scores <- function(fit, newdata) {
  z <- if (startsWith(newdata$id[1L], "S")) c(-.3, -.1, .1, .3) else c(-.1, .1)
  list(logit = z, prob = plogis(z))
}
mock$source_odds_weights <- function(fit, historical, config, stage, ...) {
  list(ess = nrow(historical), weights = rep(1, nrow(historical)))
}
planner <- plan_ec_information
environment(planner) <- mock
set.seed(777L)
caller_rng <- .Random.seed
old <- planner(s1, hist, cfg, streams$planning_prediction)
captured <- planner(s1, hist, cfg, streams$planning_prediction, capture_bank = TRUE)
stopifnot(identical(.Random.seed, caller_rng),
  identical(old, captured[names(captured) != "planning_bank"]),
  !"planning_bank" %in% names(old),
  length(captured$planning_bank$predictive_scores) == cfg$B,
  all(lengths(captured$planning_bank$predictive_scores) == cfg$M),
  identical(captured$planning_bank$z_historical, c(-.1, .1)))
for (b in seq_len(cfg$B)) {
  z <- captured$planning_bank$predictive_scores[[b]]
  stopifnot(identical(min(z), captured$draws$lower[b]),
    identical(max(z), captured$draws$upper[b]))
}
expect_error(planner(s1, hist, cfg, streams$planning_prediction,
  capture_bank = NA), "capture_bank")

matching <- aim1_matching_plan
environment(matching) <- mock
mp <- matching(captured$planning_bank, hist, cfg)
stopifnot(length(mp$matches) == cfg$B, all(mp$draws$available),
  identical(mp$predictive_scores, captured$planning_bank$predictive_scores))
changed <- hist; changed$X5[1] <- 10
expect_error(matching(captured$planning_bank, changed, cfg), "unchanged")
changed_bank <- captured$planning_bank
changed_bank$predictive_scores[[1L]] <- numeric()
expect_error(matching(changed_bank, hist, cfg), "draw was changed")

# Expected numerical prediction failure retains the fixed-size partial bank.
partial <- planner(s1, hist, cfg, streams$planning_prediction,
  faults = list(planning_prediction = TRUE), capture_bank = TRUE)
stopifnot(partial$status == "numerical_fallback", is.na(partial$planning_ess),
  partial$ec_credit == 0, length(partial$planning_bank$predictive_scores) == cfg$B,
  all(lengths(partial$planning_bank$predictive_scores) == 0L))
pm <- matching(partial$planning_bank, hist, cfg)
stopifnot(pm$status == "numerical_fallback", is.na(pm$planning_ess), pm$ec_credit == 0,
  pm$n_cc_plan == cfg$M, !any(pm$draws$available))

# A failure after drawing scores must retain those same complete vectors.
weight_mock <- new.env(parent = mock)
weight_mock$prototype_support_indices <- function(reference, historical, radius, stage) seq_along(historical)
weight_mock$source_odds_weights <- function(...) stop_prototype_numerical("planning", "test_weight_failure")
weight_planner <- plan_ec_information
environment(weight_planner) <- weight_mock
after_draw <- weight_planner(s1, hist, cfg, streams$planning_prediction, capture_bank = TRUE)
stopifnot(after_draw$status == "numerical_fallback",
  all(lengths(after_draw$planning_bank$predictive_scores) == cfg$M),
  identical(after_draw$planning_bank$predictive_scores, captured$planning_bank$predictive_scores))
reselected <- matching(after_draw$planning_bank, hist, cfg)
stopifnot(all(reselected$draws$available))
weight_mock$fit_prototype_source <- function(...) stop("planner_software_error_marker")
expect_error(weight_planner(s1, hist, cfg, streams$planning_prediction, capture_bank = TRUE),
  "planner_software_error_marker")

empty <- planner(s1, hist[FALSE, ], cfg, streams$planning_prediction, capture_bank = TRUE)
em <- matching(empty$planning_bank, hist[FALSE, ], cfg)
stopifnot(em$status == "empty_history", identical(em$planning_ess, 0),
  nrow(em$draws) == 0L, em$n_cc_plan == cfg$M)

# End lock never calls the first-checkpoint helper and never alters labels.
labels <- c("E", "CC", "E", "CC", "E")
plan <- list(n_cc_plan = 2L)
data <- list(historical = hist[FALSE, ], trial_candidates = candidates)
po <- aim1_implement_planning_only(data, plan, labels, cfg)
stopifnot(identical(po$trial$arm, labels), identical(po$allocation$full, labels),
  is.na(po$allocation$trigger_index), is.na(po$operation$ess),
  identical(po$ess_lock, 0), po$operation$n_cc_final == 2L,
  !po$ec_eligible, is.null(po$operation$fit), is.null(po$operation$weights))
data$trial_candidates$Y <- seq_len(6L) %% 2L
blind <- aim1_implement_planning_only(data, plan, labels, cfg)
stopifnot(identical(blind, po), !"Y" %in% names(blind$trial))
expect_error(aim1_implement_planning_only(data, plan, rev(labels)[-1L], cfg),
  "complete initial quota")

lock_mock <- new.env(parent = .GlobalEnv)
lock_mock$fit_prototype_source <- function(...) stop_prototype_numerical("lock", "test_failure")
po_fun <- aim1_implement_planning_only
environment(po_fun) <- lock_mock
data$historical <- hist
failed <- po_fun(data, plan, labels, cfg)
stopifnot(is.na(failed$ess_lock), !failed$ec_eligible,
  failed$operation$lock_status == "numerical_fallback", failed$operation$n_cc_final == 2L)
lock_mock$fit_prototype_source <- function(...) stop("software_error_marker")
expect_error(po_fun(data, plan, labels, cfg), "software_error_marker")

# The lexical matching adapter must not replace the global selector.
selector_before <- prototype_support_indices
impl_mock <- new.env(parent = .GlobalEnv)
impl_mock$reassess_lock_topup <- function(accrued, historical, ...) {
  idx <- prototype_support_indices(c(0, .1), c(0, .1), .05, "unit")
  list(locked_ec = historical[idx, , drop = FALSE])
}
impl_mock$implement_stage2 <- function(data, plan, config, streams, audit) {
  got <- reassess_lock_topup(data$trial_candidates[1:2, ], data$historical)
  list(locked_ec = got$locked_ec, allocation = list(trigger_index = 2L))
}
environment(impl_mock$reassess_lock_topup) <- impl_mock
environment(impl_mock$implement_stage2) <- impl_mock
mi <- aim1_implement_matching
environment(mi) <- impl_mock
mi_result <- mi(data, plan, cfg, streams)
stopifnot(identical(prototype_support_indices, selector_before),
  identical(mi_result$locked_ec$id, hist$id),
  identical(mi_result$checkpoint_matching$matches$reference_id, c("T1", "T2")))
cat("PASS: Aim 1 comparator contracts, shared-bank capture/default regression and expected failures\n")
