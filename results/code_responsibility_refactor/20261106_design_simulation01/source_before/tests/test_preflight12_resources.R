# Deterministic resource arithmetic/contract checks; no patient or RNG generator.
run_preflight12_resource_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    if (!isTRUE(value)) stop(paste("Resource test failed:", label), call. = FALSE)
    checks <<- checks + 1L
  }
  rejects <- function(expr, label) check(inherits(tryCatch(force(expr), error = identity), "error"), label)
  cfg <- list(candidates = 140:200, n_S = 68L, r_L = 28L, r_U = 45L, p0 = .45, p1 = .60)
  ids <- c("resource-test-a", "resource-test-b", "resource-test-c")
  candidates <- setNames(lapply(ids, function(id) list(target_rule = list(
    mapping = data.frame(x = 29:44, M = c(0L, rep(140L, 15L)))))), ids)
  prep <- list(config = cfg, shortlist_ids = ids, candidates = candidates)
  host <- list(logical_cpus = 8, physical_cpus = 8, ram_bytes = 17179869184,
    disk_available_bytes = 6922240000, R_version = "4.6.1", project_root = getwd(),
    package_versions = list(brglm2 = "1.1.1", detectseparation = "0.4.0", jsonlite = "2.0.0"))
  budget <- list(R = 2000L, B = 1000L, B_boot = 1000L)
  had_rng <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  original_rng <- if (had_rng) get(".Random.seed", envir = .GlobalEnv) else NULL
  plan <- preflight12_resource_plan(prep, budget, host, "386214537f8dac33967dbc7576053ab533f0e262")
  check(identical(plan$resource_readiness, "not_ready"), "capacity is not asserted")
  check(plan$workload$requested_trial_tasks == 12000, "trial task cap")
  check(plan$workload$planning_cohort_range$maximum == 12000000, "planning cap")
  check(plan$workload$primary_bootstrap_draw_range$maximum == 12000000, "primary bootstrap cap")
  check(plan$workload$including_whole_analysis_fallback_attempt_range$maximum == 24000000, "fallback attempts cap")
  check(plan$workload$shared_reservoirs_eager_preparation == 4000, "shared eager reservoirs count")
  check(plan$workload$numeric_covariate_payload_bytes_only == 90720000, "typed payload arithmetic only")
  check(plan$storage_table$compact_checkpoints == 12000 && plan$storage_table$representative_full_audits == 6, "audit retention counts")
  check(is.null(plan$storage_table$storage_reserve_bytes), "no invented reserve")
  check(!plan$storage_table$use_batch11_per_draw_full_audit_as_formal_multiplier, "no per-draw storage scaling")
  check(plan$profile$workers == 1L && !plan$profile$formal_launch_permitted, "frozen serial/no launch")
  check(all(unlist(plan$preflight_execution_counts) == 0), "zero execution counts")
  check(abs(plan$cost_table$illustrative_planning_seconds_if_all_stage2 - 16850.55) < 1e-8, "planning rate independently computed")
  check(abs(plan$cost_table$illustrative_primary_hybrid_bootstrap_seconds_if_all_stage2 - 183771.9) < 1e-7, "bootstrap rate independently computed")
  check(!plan$cost_table$runtime_guarantee, "no runtime guarantee")
  check(all(vapply(plan$static_engine_assessment[c("compact_all_trials", "execution_is_serial",
    "hashes_full_production_context_per_trial", "representative_tasks_are_predeclared")], isTRUE, logical(1))), "saved source patterns match")
  p0 <- sum(dbinom(30:44, 68, .45)); p1 <- sum(dbinom(30:44, 68, .60))
  check(abs(plan$workload$candidate_reference_expectations[[1L]]$expected_stage2_tasks_reference_only -
      2000 * (p0 + p1)) < 1e-9, "M=0 excluded from gate workload expectation")
  one <- prep; one$shortlist_ids <- ids[1L]
  one_plan <- preflight12_resource_plan(one, budget, host, "test-source")
  check(one_plan$workload$requested_trial_tasks == 4000 && one_plan$workload$shared_reservoirs_eager_preparation == 4000,
    "tasks scale with candidates, shared reservoirs do not")
  empty <- prep; empty$shortlist_ids <- character()
  empty_plan <- preflight12_resource_plan(empty, budget, host, "test-source")
  check(empty_plan$workload$requested_trial_tasks == 0 && empty_plan$workload$shared_reservoirs_eager_preparation == 0,
    "empty shortlist allocates no work")
  no_disk <- host; no_disk$disk_available_bytes <- NULL
  missing_plan <- preflight12_resource_plan(one, budget, no_disk, "test-source")
  check("missing_host_disk_available_bytes" %in% vapply(missing_plan$readiness_issues, `[[`, "", "code"), "missing host evidence reported")
  bad <- budget; bad$R <- 5L
  rejects(preflight12_resource_plan(prep, bad, host, "test-source"), "no debug budget")
  bad <- budget; bad$B_boot <- NULL
  rejects(preflight12_resource_plan(prep, bad, host, "test-source"), "no guessed bootstrap budget")
  bad_prep <- prep; bad_prep$shortlist_ids <- c(ids, "fourth")
  rejects(preflight12_resource_plan(bad_prep, budget, host, "test-source"), "no fourth candidate")
  bad_prep <- prep; bad_prep$candidates[[ids[1L]]]$target_rule$mapping <-
    bad_prep$candidates[[ids[1L]]]$target_rule$mapping[-1L, ]
  rejects(preflight12_resource_plan(bad_prep, budget, host, "test-source"), "all continuation rows required")
  check(identical(had_rng, exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) &&
      (!had_rng || identical(original_rng, get(".Random.seed", envir = .GlobalEnv))), "RNG untouched")
  list(status = "passed", checks = checks, patient_generations = 0L,
    reservoir_generations = 0L, bootstrap_draws = 0L)
}
