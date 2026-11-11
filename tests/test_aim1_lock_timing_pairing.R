# Small fixed-input fixtures for both lock timings. No formal plan is executed.
source("R/load_aim1.R")
source("user/simulation_aim1.R")

test_lock_timing_pairing <- function() {
  scratch <- tempfile("aim1-lock-timing-")
  dir.create(scratch)
  on.exit(unlink(scratch, recursive = TRUE), add = TRUE)

  # Use the real scheduler with a test-only spec and tiny numerical budgets.
  prepare_fixture <- prepare_aim1_plan
  scope <- new.env(parent = globalenv())
  scope$.aim1_spec <- identity
  environment(prepare_fixture) <- scope

  build_packet <- .aim1_build_packet
  run_conduct <- .aim1_conduct_all
  calls <- c(packet = 0L, conduct = 0L)
  assign(".aim1_build_packet", function(...) {
    calls[["packet"]] <<- calls[["packet"]] + 1L
    build_packet(...)
  }, envir = globalenv())
  assign(".aim1_conduct_all", function(...) {
    calls[["conduct"]] <<- calls[["conduct"]] + 1L
    run_conduct(...)
  }, envir = globalenv())
  on.exit({
    assign(".aim1_build_packet", build_packet, envir = globalenv())
    assign(".aim1_conduct_all", run_conduct, envir = globalenv())
  }, add = TRUE)

  conduct_components <- .aim1_conduct_components()
  outcome_components <- c("trial_outcomes", "historical_outcomes")
  for (i in seq_along(c("kappa_030", "kappa_070"))) {
    sensitivity <- c("kappa_030", "kappa_070")[[i]]
    output <- file.path(scratch, sensitivity)
    spec <- aim1_config(output, 61010L + i, design_reference_parameters()$manuscript_commit,
      x = 42L, M = 101L, n_H = 300L, R = 2L, scenario_ids = c("H0", "H1"),
      lambda = .50, B = 8L, B_boot = 8L)
    spec$sensitivity <- sensitivity
    spec$methods <- "support"
    names(spec$settings) <- sensitivity
    plan <- prepare_fixture(spec)
    stopifnot(plan$test_only, length(unique(plan$tasks$conduct_id)) == 2L,
      all(table(plan$tasks$conduct_id) == 2L), !anyDuplicated(plan$rng_schedule$rng_state),
      nrow(plan$rng_schedule) == 2L * (length(conduct_components) + 2L * 4L))

    rng_by_scenario <- setNames(lapply(c("H0", "H1"), function(scenario) {
      task <- .aim1_task(plan, sensitivity, scenario, 1L)
      plan$streams[[task$task_id]]
    }), c("H0", "H1"))
    h0 <- rng_by_scenario$H0
    h1 <- rng_by_scenario$H1
    stopifnot(identical(h0$shared[conduct_components], h1$shared[conduct_components]),
      !any(vapply(outcome_components, function(component) {
        identical(h0$shared[[component]], h1$shared[[component]])
      }, logical(1))),
      !any(vapply(names(h0$methods$support), function(component) {
        identical(h0$methods$support[[component]], h1$methods$support[[component]])
      }, logical(1))))

    # Exercise either scenario arriving first and read the persisted conduct
    # from the other scenario's task. The second task must not rebuild it.
    order <- if (i == 1L) c("H0", "H1") else c("H1", "H0")
    value <- setNames(lapply(order, function(scenario) {
      .aim1_run_replicate(plan, sensitivity, scenario, 1L)
    }), order)
    stopifnot(all(calls == i), value$H0$test_only, value$H1$test_only)
    null <- value$H0$shared_packet
    alt <- value$H1$shared_packet
    null_impl <- value$H0$method_results$support$implementation
    alt_impl <- value$H1$method_results$support$implementation
    stopifnot(identical(value$H0$task$conduct_id, value$H1$task$conduct_id),
      identical(value$H0$method_records$conduct_id, value$H1$method_records$conduct_id),
      identical(null$data$stage1, alt$data$stage1),
      identical(null$data$historical, alt$data$historical),
      identical(null$data$trial_candidates, alt$data$trial_candidates),
      identical(null$support_plan$draws, alt$support_plan$draws),
      identical(null_impl$allocation, alt_impl$allocation),
      identical(null_impl$locked_ec$id, alt_impl$locked_ec$id),
      null$config$scenario == "H0", alt$config$scenario == "H1",
      abs(value$H0$method_records$true_ate) < 1e-12,
      abs(value$H1$method_records$true_ate - .15) < 1e-12,
      !identical(null$outcome_bank$trial$u_E, alt$outcome_bank$trial$u_E),
      !identical(null$outcome_bank$historical$u, alt$outcome_bank$historical$u),
      identical(null$streams, h0), identical(alt$streams, h1))
    null_indices <- value$H0$method_results$support$analysis$bootstrap_indices
    alt_indices <- value$H1$method_results$support$analysis$bootstrap_indices
    stopifnot(length(null_indices) > 0L, length(alt_indices) > 0L,
      !identical(null_indices, alt_indices),
      isTRUE(value[[order[[1L]]]]$shared_conduct$created),
      identical(value[[order[[2L]]]]$shared_conduct$created, FALSE),
      identical(value$H0$shared_conduct$md5, value$H1$shared_conduct$md5))
    task <- .aim1_task(plan, sensitivity, "H0", 1L)
    rows <- .aim1_user_completed(file.path(output, task$task_id), plan, task)
    stopifnot(identical(rows, value$H0$method_records))

    status <- .aim1_user_status(plan)
    status$status[status$replicate_id == 1L] <- "completed"
    reports <- summarize_aim1_tables(rbind(rows, value$H1$method_records), status)
    stopifnot(nrow(reports$lock_timing) == 1L,
      reports$lock_timing$R_requested == 2L,
      reports$lock_timing$R_completed == 1L,
      reports$lock_timing$R_both_scenarios_completed == 1L,
      reports$lock_timing$mean_n_cc_final == rows$n_cc_final,
      identical(sort(reports$sensitivity$scenario_id), c("H0", "H1")))

    # Declared prior registries still reject reuse, including conduct states.
    prior <- file.path(scratch, paste0(sensitivity, "-prior.csv"))
    write.csv(plan$rng_schedule[plan$rng_schedule$component == conduct_components[[1L]], ],
      prior, row.names = FALSE)
    spec$prior_rng_schedule_files <- prior
    error <- tryCatch(prepare_fixture(spec), error = identity)
    stopifnot(inherits(error, "error"), grepl("overlap", conditionMessage(error)))
  }
}

test_lock_timing_pairing()
cat("PASS: both lock timings build one conduct packet, with separate scenario outcomes and bootstrap streams.\n")
