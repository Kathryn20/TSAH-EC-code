# Finite common-capacity/prefix fixtures. No operating-characteristic evaluation.
source("R/load_simulation.R")
require_prototype_dependencies()
checks <- 0L
check <- function(x, label) {
  checks <<- checks + 1L
  if (!isTRUE(x)) stop("Reservoir test failed: ", label)
}
rejects <- function(expr) inherits(suppressMessages(tryCatch({force(expr); NULL}, error = identity)), "error")
s <- prepare_simulation_scenario("H1"); streams <- make_complete_trial_streams(20261027L)
set.seed(815); before <- .Random.seed; kind <- RNGkind()
r <- make_stage2_reservoir(10L, s, streams)
check(identical(before, .Random.seed) && identical(kind, RNGkind()), "generation preserves caller RNG")
check(isTRUE(validate_stage2_reservoir(r, s, streams)), "sealed generating inputs validate")
a <- consume_stage2_reservoir(8L, s, streams, r)
b <- consume_stage2_reservoir(10L, s, streams, r)
check(identical(a$trial_candidates, b$trial_candidates[1:16, ]), "different M share exact patient prefix")
check(identical(a$historical, b$historical) && nrow(a$historical) == 230L, "common history independent of M")
check(!any(c("Y", "arm", "response_probability") %in% names(b$trial_candidates)), "reservoir is baseline only")
for (bad in list(0, -1, 1.5, NA_real_, "10")) {
  check(rejects(make_stage2_reservoir(bad, s, streams)), "invalid capacity rejected")
}
check(rejects(consume_stage2_reservoir(11L, s, streams, r)), "fixed capacity cannot expand")
check(rejects(consume_stage2_reservoir(0L, s, streams, r)), "M0 cannot consume Stage 2")
bad <- r; bad$trial_candidates$X5[1] <- 100
check(rejects(validate_stage2_reservoir(bad, s, streams)), "changed data signature rejected")
check(rejects(validate_stage2_reservoir(r, prepare_simulation_scenario("H0"), streams)), "scenario binding enforced")
check(rejects(validate_stage2_reservoir(r, s, make_complete_trial_streams(20261028L))), "stream binding enforced")
bad <- r; bad$trial_candidates$Y <- 0
bad$reservoir_signature <- .simulation_signature(bad[setdiff(names(bad), "reservoir_signature")])
check(rejects(validate_stage2_reservoir(bad, s, streams)), "outcome fields rejected even if resealed")

# Explicit test fixture: same cohort, two genuine planning mappings on tiny grids.
commit <- "386214537f8dac33967dbc7576053ab533f0e262"
rules <- lapply(c(8L, 10L), function(m) freeze_target_map(
  build_design_target_map(5L, 1L, 4L, c(1,1), c(9,11), .8, .1, .35, m), commit))
fixture <- generate_stage1_cohort(5L, s, streams); fixture$Y <- c(1L,1L,1L,0L,0L)
run <- list(seed = 20261027L, B = 2L, B_boot = 3L,
  mode = "single_complete_trial_debug", test_only = TRUE)
run_rule <- function(rule, reservoir = r) {
  design <- list(planning_config = rule$config, manuscript_commit = commit,
    kappa = .5, rho_min = .25, alpha_star = .05, xi = .5,
    source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
  simulate_complete_trial(rule, design, s, run,
    failure_dir = file.path(tempdir(), "reservoir_unit_failures"), test_mode = TRUE,
    stage1_fixture = fixture, component_streams = streams, stage2_reservoir = reservoir)
}
x <- run_rule(rules[[1]]); y <- run_rule(rules[[2]])
check(x$record$M == 8L && y$record$M == 10L, "two candidate M values actually consumed")
check(identical(x$data$stage1, y$data$stage1), "paired cohort unchanged")
check(identical(x$data$trial_candidates, y$data$trial_candidates[1:16, ]), "runner consumes common prefix")
check(x$record$n_e == 8L && y$record$n_e == 10L && y$record$n_cc <= 10L,
      "reservoir capacity never inflates actual enrollment")
check(nrow(x$outcomes$trial) == x$record$n_e + x$record$n_cc &&
      nrow(y$outcomes$trial) == y$record$n_e + y$record$n_cc,
      "only recruited patients have trial outcomes")
check(!any(fixture$id %in% x$outcomes$trial$id), "Stage 1 excluded from final trial cohort")
check(all(x$analysis$locked_ids %in% r$historical$id), "analysis uses only locked historical IDs")
check(identical(x$analysis$locked_ids, x$implementation$locked_ec$id), "lock unchanged by shared capacity")

# Context guards stop identity/audit errors before generating any replicate.
source("R/simulation/simulation_replicates.R")
context <- list(schema = "tsah_calibration_context_v1", task_namespace = "unit_reservoir_context",
  candidate_id = rules[[1]]$rule_id, search_signature = "unit_search_signature",
  streams = list(H1 = list(`1` = streams)),
  shared_reservoirs = list(H1 = list(`1` = r)),
  rng_schedule = data.frame(scenario_id = "H1", replicate_id = 1L,
    component = names(streams), rng_state = vapply(streams, paste, character(1), collapse = ":")))
design <- list(planning_config = rules[[1]]$config, manuscript_commit = commit,
  kappa = .5, rho_min = .25, alpha_star = .05, xi = .5,
  source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
prepare_context <- function(ctx) prepare_trial_batch(rules[[1]], design, list(H1 = s),
  "calibration_debug", data.frame(profile_id = "unit_test_context", R = 1L, B = 2L, B_boot = 3L),
  20261027L, calibration_context = ctx)
check(isTRUE(.batch4_validate(prepare_context(context))), "matching context seals before data generation")
bad <- context; bad$candidate_id <- "foreign_candidate"
check(rejects(prepare_context(bad)), "foreign context candidate rejected")
bad <- context; bad$rng_schedule$rng_state[1L] <- bad$rng_schedule$rng_state[2L]
check(rejects(prepare_context(bad)), "false RNG audit row rejected")
bad <- context; bad$rng_schedule <- rbind(bad$rng_schedule, bad$rng_schedule[1L, ])
check(rejects(prepare_context(bad)), "duplicate RNG audit entry rejected")
cat("Simulation-reservoir checks passed:", checks, "\n")
