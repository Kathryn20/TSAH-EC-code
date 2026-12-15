# Local scientific regression only: two test-only scenario packets and one
# same-stream final-analysis reference. No formal preparation or RCC call.
.supp_scientific_pair_test <- function() {
stopifnot(requireNamespace("tsahec", quietly = TRUE), requireNamespace("jsonlite", quietly = TRUE))
ns <- asNamespace("tsahec")
stopifnot(identical(ns$.tsahec_package_provenance()$source_commit,
  "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51"))
unit <- new.env(parent = globalenv())
sys.source("user/supplementary_rcc.R", envir = unit)

output <- path.expand(Sys.getenv("TSAHEC_SUPPLEMENTARY_PAIR_TEST_OUTPUT",
  "results/supplementary_implementation/20261124/scientific_pair"))
if (file.exists(output)) stop("Preserve the previous scientific pair audit; use a new explicit local test output.")
dir.create(output, recursive = TRUE)
output <- normalizePath(output, mustWork = TRUE)
checks <- character()
check <- function(name, ...) {
  stopifnot(...)
  checks <<- c(checks, name)
  cat("PASS:", name, "\n"); flush.console()
}
same <- function(x, y) isTRUE(all.equal(x, y, tolerance = 0, check.attributes = TRUE))
started <- proc.time()[["elapsed"]]

# Reserve both complete 10-component seed blocks conservatively before patients.
seeds <- c(H0 = 2026112401L, H1 = 2026112402L)
blocks <- list(); reservation <- list()
for (scenario in names(seeds)) {
  blocks[[scenario]] <- ns$make_prototype_streams(seeds[[scenario]])
  reservation[[scenario]] <- data.frame(purpose = "local_supplementary_scientific_pair_test",
    test_only = TRUE, scenario_id = scenario, seed = seeds[[scenario]],
    component = names(blocks[[scenario]]),
    rng_state = vapply(blocks[[scenario]], paste, character(1), collapse = ":"),
    reservation = "entire_generated_seed_block_including_unused_states")
  utils::write.csv(do.call(rbind, reservation), file.path(output, "rng_schedule.csv"), row.names = FALSE)
}
reserved <- do.call(rbind, reservation); rownames(reserved) <- NULL
check("both complete test seed blocks reserved before data generation",
  nrow(reserved) == 20L, !anyDuplicated(reserved$rng_state))
saveRDS(blocks, file.path(output, "reserved_component_blocks.rds"), version = 3L)

# Reuse an existing explicit n70 debug fixture and its calibrated DGP truths.
# This private test construction neither grants nor bypasses formal qualification.
plan <- readRDS("results/aim1_current_debug/20261118_pair02/user_plan.rds")
plan$spec$methods <- "support"
plan$spec$sensitivity <- "kappa_030"
plan$spec$settings <- list(kappa_030 = list(lambda = .50, baseline_profile = "stable"))
plan$spec$B <- 50L
plan$spec$B_boot <- 100L
plan$spec$master_seed <- seeds[["H0"]]
plan$spec$R <- 1L
plan$spec$prior_rng_schedule_files <- character()
plan$spec$output_dir <- file.path(output, "packets")
plan$spec$plan_name <- "supplementary_scientific_pair_debug"
plan$test_only <- TRUE
plan$M_source <- plan$spec$M_source <- "supplied_debug"
plan$calibration_status <- "not_calibrated"
plan$validation_status <- "not_performed"
plan$validation_handoff <- NULL
plan$tasks <- data.frame(replicate_id = 1L, scenario_id = c("H0", "H1"),
  setting_id = "kappa_030", task_id = paste0("kappa_030__", c("H0", "H1"), "__00001"),
  packet_id = paste0("debug-supp-pair-", c("H0", "H1")),
  conduct_id = "conduct-debug-supp-kappa030-pair01", stringsAsFactors = FALSE)
conduct_names <- ns$.aim1_conduct_components()
shared_names <- c(conduct_names, "trial_outcomes", "historical_outcomes")
plan$streams <- setNames(lapply(c("H0", "H1"), function(scenario) {
  shared <- blocks[[scenario]][shared_names]
  shared[conduct_names] <- blocks$H0[conduct_names]
  list(shared = shared, methods = list(support = blocks[[scenario]][c("bootstrap_hybrid", "bootstrap_cc")]))
}), plan$tasks$task_id)
used <- lapply(seq_len(nrow(plan$tasks)), function(i) {
  task <- plan$tasks[i, ]
  names <- if (i == 1L) names(blocks$H0) else setdiff(names(blocks$H1), conduct_names)
  data.frame(task_id = task$task_id, packet_id = task$packet_id,
    setting_id = task$setting_id, scenario_id = task$scenario_id, replicate_id = 1L,
    owner = ifelse(names %in% shared_names, "shared", "support"), component = names,
    rng_state = vapply(blocks[[task$scenario_id]][names], paste, character(1), collapse = ":"),
    conduct_id = task$conduct_id, stringsAsFactors = FALSE)
})
plan$rng_schedule <- do.call(rbind, used); rownames(plan$rng_schedule) <- NULL
plan$plan_id <- "supplementary-scientific-pair-debug"
plan$signature <- ns$.target_rule_md5(unclass(plan)[setdiff(names(plan), "signature")])
saveRDS(plan, file.path(output, "test_only_plan.rds"), version = 3L)
utils::write.csv(plan$rng_schedule, file.path(output, "used_rng_schedule.csv"), row.names = FALSE)
signature <- ns$.target_rule_md5(list(purpose = "local_scientific_pair_test", plan = plan$signature))
check("test-only plan keeps fixed n70 x42 M155 nH300 and low local budget",
  identical(plan$test_only, TRUE), identical(plan$M_source, "supplied_debug"),
  identical(plan$spec[c("n_S", "x", "M", "n_H", "B", "B_boot")],
    list(n_S = 70L, x = 42L, M = 155L, n_H = 300L, B = 50L, B_boot = 100L)),
  nrow(plan$rng_schedule) == 14L, !anyDuplicated(plan$rng_schedule$rng_state))
check("conduct states shared while outcomes and bootstrap remain distinct",
  identical(plan$streams[[1L]]$shared[conduct_names], plan$streams[[2L]]$shared[conduct_names]),
  !identical(plan$streams[[1L]]$shared$trial_outcomes, plan$streams[[2L]]$shared$trial_outcomes),
  !identical(plan$streams[[1L]]$shared$historical_outcomes, plan$streams[[2L]]$shared$historical_outcomes),
  !identical(plan$streams[[1L]]$methods$support, plan$streams[[2L]]$methods$support))

rows <- list(); receipts <- list(); tasks <- list()
for (scenario in c("H0", "H1")) {
  task <- ns$.aim1_task(plan, "kappa_030", scenario, 1L)
  tasks[[scenario]] <- task
  path <- file.path(plan$spec$output_dir, task$task_id)
  cat("Running local test-only", scenario, "Support packet...\n"); flush.console()
  rows[[scenario]] <- unit$.supp_compute_packet(ns, plan, task, path, signature)
  receipts[[scenario]] <- readRDS(file.path(path, "completion.rds"))
  check(paste(scenario, "lightweight receipt passes read/skip validation"),
    identical(rows[[scenario]], unit$.supp_read_completion(path, plan, task, signature)),
    rows[[scenario]]$test_only, rows[[scenario]]$B == 50L, rows[[scenario]]$B_boot == 100L)
}
records <- do.call(rbind, rows); rownames(records) <- NULL
utils::write.csv(records, file.path(output, "method_records.csv"), row.names = FALSE)
shared_fields <- c("planning_ess", "n_cc_plan", "checkpoint_index", "n_e_op", "n_cc_op",
  "n_locked_ec", "ess_op", "ess_lock", "n_e_final", "n_cc_final", "topup_count",
  "lock_index", "remaining_cc_at_lock")
check("H0/H1 operational and recruitment fields agree exactly",
  all(vapply(shared_fields, function(k) same(records[[k]][1L], records[[k]][2L]), logical(1))))
check("baseline allocation lock identities and cache hashes agree",
  identical(receipts$H0$baseline_signature, receipts$H1$baseline_signature),
  identical(receipts$H0$identities$support$allocation, receipts$H1$identities$support$allocation),
  identical(receipts$H0$identities$support$locked_ids, receipts$H1$identities$support$locked_ids),
  identical(receipts$H0$shared_conduct$md5, receipts$H1$shared_conduct$md5),
  isTRUE(receipts$H0$shared_conduct$created), identical(receipts$H1$shared_conduct$created, FALSE))
check("scenario outcome banks differ",
  !identical(receipts$H0$outcome_bank_signature, receipts$H1$outcome_bank_signature))

# One same-input reference call through the unchanged final-method function.
task <- tasks$H1
context <- new.env(parent = emptyenv())
cache <- ns$.aim1_shared_conduct_path(plan, task)
shared <- ns$.aim1_shared_conduct(plan, task, cache, context)
packet <- shared$packet
packet$outcome_bank <- ns$aim1_make_outcome_bank(packet$data, task$truth, packet$config, packet$streams$shared)
reference <- ns$.aim1_execute_method(plan, task, "support", packet,
  shared$conduct$implementations$support,
  c(packet$streams$shared, packet$streams$methods$support), shared$conduct$audits$support)
reference_row <- ns$aim1_method_record(plan, task, "support", packet$config, reference, 0,
  audit_path = file.path(output, "reference_method.rds"))
saveRDS(reference, file.path(output, "reference_method.rds"), version = 3L)
compare_fields <- c("planning_ess", "n_cc_plan", "checkpoint_index", "n_e_final", "n_cc_final",
  "final_ec_ess", "ate", "se", "ci_lower", "ci_upper", "ci_level", "ci90_lower", "ci90_upper",
  "p_one_sided", "phi2", "analysis_branch", "analysis_status", "hybrid_boot_attempted", "hybrid_boot_valid")
check("lightweight H1 agrees exactly with unchanged same-stream method reference",
  all(vapply(compare_fields, function(k) same(rows$H1[[k]], reference_row[[k]]), logical(1))))
check("re-reading completed H0/H1 receipts preserves their file hashes",
  all(vapply(c("H0", "H1"), function(scenario) {
    path <- file.path(plan$spec$output_dir, tasks[[scenario]]$task_id)
    before <- unname(tools::md5sum(file.path(path, "completion.rds")))
    unit$.supp_read_completion(path, plan, tasks[[scenario]], signature)
    identical(before, unname(tools::md5sum(file.path(path, "completion.rds"))))
  }, logical(1))))
actual_bootstrap <- sum(records$hybrid_boot_attempted, records$cc_boot_attempted, na.rm = TRUE) +
  nrow(reference$analysis$bootstrap)
result <- list(status = "passed", purpose = "local_scientific_pair_regression", test_only = TRUE,
  checks = checks, scenario_packets_executed = 2L, reference_final_analyses = 1L,
  final_analyses_executed = 3L, B = 50L, B_boot = 100L,
  actual_bootstrap_draws = actual_bootstrap, complete_seed_blocks_reserved = 2L,
  reserved_component_states = nrow(reserved), used_unique_component_states = nrow(plan$rng_schedule),
  formal_prepare_executions = 0L, formal_simulation_executions = 0L, RCC_jobs_submitted = 0L,
  package_source_commit = ns$.tsahec_package_provenance()$source_commit,
  elapsed_seconds = proc.time()[["elapsed"]] - started)
jsonlite::write_json(result, file.path(output, "checks.json"), auto_unbox = TRUE, pretty = TRUE)
writeLines(c("Local test-only supplementary scientific pair.",
  "H0 and H1 each execute one Support packet at B50/B_boot100; one H1 final analysis is repeated with identical inputs/streams for regression.",
  "No formal preparation, trial batch, calibration, independent validation or RCC task executes.",
  "rng_schedule.csv conservatively reserves all 20 generated component states, including the six unused H1 conduct states.",
  "The test-only plan is constructed privately from an existing n70 fixture; public formal qualification is unchanged."),
  file.path(output, "README.txt"))
print(records[c("scenario_id", "planning_ess", "n_cc_plan", "checkpoint_index", "n_cc_final",
  "n_locked_ec", "ess_op", "ate", "se", "ci_level", "phi2")], row.names = FALSE)
cat("PASS: scientific pair regression saved in", output, "\n")
}
.supp_scientific_pair_test()
rm(.supp_scientific_pair_test)
