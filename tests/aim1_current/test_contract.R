# Local metadata checks only: no baselines, outcomes, trial or bootstrap.
source("user/aim1_debug.R")
ns <- asNamespace("tsahec")
original <- lapply(c(".aim1_spec", ".aim1_config", "prepare_aim1_plan", "run_aim1_replicate"),
                   function(name) body(get(name, ns)))
engine <- aim1_debug_engine()
root <- tempfile("aim1-contract-", tmpdir = "/private/tmp")
spec <- aim1_debug_config(root, 2026111816L, character())
plan <- engine$prepare_aim1_plan(spec)
engine$validate_aim1_plan(plan)
stopifnot(plan$test_only, plan$M_source == "supplied_debug",
  plan$validation_status == "not_performed", nrow(plan$tasks) == 2L,
  nrow(plan$rng_schedule) == 32L, !anyDuplicated(plan$rng_schedule$rng_state))
task <- get(".aim1_task", engine, inherits = TRUE)(plan, "moderate", "H0", 1L)
config <- engine$.aim1_config(plan, task)
stopifnot(config$n_S == 70L, config$x == 42L, config$M == 155L, config$n_H == 300L,
  config$r_L == 20L, config$r_U == 50L, config$B == 1000L, config$B_boot == 1000L,
  config$test_only, config$manuscript_commit == plan$source$manuscript_commit)
failure <- function(expr) stopifnot(inherits(tryCatch({ force(expr); NULL }, error = identity), "error"))
for (name in c("n_S", "x", "M", "n_H", "R", "B", "B_boot")) {
  bad <- spec; bad[[name]] <- bad[[name]] + 1L
  failure(engine$prepare_aim1_plan(bad))
}
bad <- spec; bad$M_source <- "validated_aim2"; failure(engine$.aim1_spec(bad))
bad <- plan; bad$test_only <- FALSE
bad$signature <- ns$.target_rule_md5(unclass(bad)[setdiff(names(bad), "signature")])
failure(engine$validate_aim1_plan(bad))
failure(ns$.aim1_spec(spec))
old <- spec; old$n_S <- 68L; old$x <- 41L; old$M <- 140L
stopifnot(ns$.aim1_spec(old)$n_S == 68L)
for (i in seq_along(original)) stopifnot(identical(original[[i]], body(get(
  c(".aim1_spec", ".aim1_config", "prepare_aim1_plan", "run_aim1_replicate")[[i]], ns))))
for (name in c(".aim1_spec", ".aim1_config", "prepare_aim1_plan", "run_aim1_replicate")) {
  stopifnot(identical(environment(get(name, ns)), ns))
}
for (name in c("plan_ec_information", "aim1_matching_plan", "implement_stage2",
  "analyze_locked_stage2", "aim1_make_outcome_bank", "aim1_apply_outcomes")) {
  stopifnot(identical(get(name, engine, inherits = TRUE), get(name, ns)))
}
for (name in c("prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate",
  ".aim1_run_replicate", ".aim1_build_packet")) {
  stopifnot(identical(body(get(name, engine)), body(get(name, ns))))
}
fixture <- tempfile("aim1-source-fixture-", fileext = ".R")
writeLines("# immutable unit source", fixture)
drift_engine <- aim1_debug_engine(fixture)
drift_plan <- drift_engine$prepare_aim1_plan(spec)
writeLines("# changed unit source", fixture)
failure(drift_engine$validate_aim1_plan(drift_plan))
prior <- tempfile("aim1-overlap-fixture-", fileext = ".csv")
utils::write.csv(data.frame(rng_state = plan$rng_schedule$rng_state[[1L]]), prior, row.names = FALSE)
bad <- spec; bad$prior_rng_schedule_files <- prior
failure(engine$prepare_aim1_plan(bad))
dir.create(root)
utils::write.csv(plan$rng_schedule, file.path(root, "rng_schedule.csv"), row.names = FALSE)
cat("PASS: current fixed debug profile, current bounds and 32 declared component states.\n")
cat("PASS: invalid dimensions/budgets and formal qualification rejected.\n")
cat("PASS: original namespace and inherited scientific functions unchanged.\n")
cat("PASS: source drift and overlapping declared RNG state rejected before patients.\n")
cat("Baseline/outcome/trial/bootstrap executions: 0.\n")
cat("Test RNG reservation:", file.path(root, "rng_schedule.csv"), "\n")
