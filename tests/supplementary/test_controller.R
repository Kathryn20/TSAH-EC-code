# Local controller contracts. Synthetic metadata are not simulated trials or
# calibration/validation evidence. Public qualification is never bypassed.
stopifnot(requireNamespace("tsahec", quietly = TRUE))
ns <- asNamespace("tsahec")
unit <- new.env(parent = globalenv())
sys.source("user/supplementary_rcc.R", envir = unit)

checks <- character()
check <- function(name, ...) {
  stopifnot(...)
  checks <<- c(checks, name)
  cat("PASS:", name, "\n")
}
fails <- function(expr, pattern = NULL) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(error, "error"))
  if (!is.null(pattern)) stopifnot(grepl(pattern, conditionMessage(error)))
  invisible(error)
}
before_rng <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
temporary <- tempfile("supplementary-controller-unit-", tmpdir = "/private/tmp")
dir.create(temporary)
review <- file.path(temporary, "validation_review"); dir.create(review)
primary <- file.path(temporary, "primary_results"); dir.create(primary)
output <- file.path(temporary, "run")
keys <- c("kappa_030", "kappa_070", "rho_min_025", "no_truncation", "omit_x5",
          "historical_minus_020", "historical_plus_020")
seeds <- setNames(2026112491:2026112497, keys)
config <- unit$supplementary_rcc_config(review, primary, output, seeds)
preview <- unit$supplementary_rcc_preview(config)
check("120 batches and exactly 28000 requested scenario analyses",
  nrow(preview) == 120L, identical(as.integer(preview$batch_id), 1:120),
  sum(preview$scenario_analyses) == 28000L,
  sum(preview$shared_conduct_pairs) == 4000L,
  all(preview$scenario_analyses[1:20] == 400L),
  all(preview$scenario_analyses[21:120] == 200L),
  all(preview$replicate_last - preview$replicate_first + 1L == 200L))
check("kappa pairs own one slot and preserve global replicate ranges",
  all(preview$scenario_mode[1:20] == "paired_H0_H1"),
  all(preview$within_pair_order[1:20] == "H0_then_H1"),
  identical(as.integer(preview$replicate_first[1:10]), seq.int(1L, 1801L, by = 200L)),
  identical(as.integer(preview$replicate_last[1:10]), seq.int(200L, 2000L, by = 200L)))
bad <- seeds; bad[2L] <- bad[1L]
fails(unit$supplementary_rcc_config(review, primary, output, bad))
fails(unit$supplementary_rcc_config(review, primary, output, seeds[-1L]))
bad <- seeds; names(bad)[1L] <- "unsupported_setting"
fails(unit$supplementary_rcc_config(review, primary, output, bad))
bad <- seeds; bad[1L] <- 1.5
fails(unit$supplementary_rcc_config(review, primary, output, bad))
bad <- config; bad$R <- 1999L
fails(unit$supplementary_rcc_preview(bad))
check("unsupported settings duplicate seeds and changed budgets rejected", TRUE)
for (p in c(primary, file.path(primary, "nested_run"), review,
            file.path(review, "nested_run"))) {
  fails(unit$supplementary_rcc_config(review, primary, p, seeds), "separate")
}
fails(unit$supplementary_rcc_config(review, primary,
  file.path(primary, "..", basename(primary), "nested_run"), seeds), "separate")
alias <- file.path(temporary, "primary_alias")
stopifnot(file.symlink(primary, alias))
fails(unit$supplementary_rcc_config(review, primary, file.path(alias, "nested_run"), seeds), "separate")
check("supplementary outputs cannot be placed in original input roots", TRUE)
setting_rows <- unit$.supp_setting_rows()
check("S1 retains all eight settings while only seven add analyses",
  nrow(setting_rows) == 8L,
  sum(setting_rows$new_scenario_analyses) == 28000L,
  setting_rows$new_scenario_analyses[setting_rows$sensitivity == "mild_baseline_shift"] == 0L,
  setting_rows$result_source[setting_rows$sensitivity == "mild_baseline_shift"] == "completed_Table7",
  setting_rows$changed_value[setting_rows$sensitivity == "omit_x5"] == "X1,X2,X3,X4,X6")
dir.create(file.path(review, "workflow"))
fails(unit$prepare_supplementary_rcc(config), "validation|Validation|authority|completion")
check("public missing-validation guard stops before output or RNG", !file.exists(output),
  identical(before_rng, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL))

# Metadata-only plans for task-assignment tests. They stay test_only and cannot
# pass the public R4000 evidence loader.
fixture <- new.env(parent = baseenv())
sys.source("tests/supplementary/fixtures_controller.R", envir = fixture)
saved_plan <- fixture$supplementary_controller_fixture$plan
build_plan <- function(key) {
  plan <- saved_plan
  plan$spec$R <- 2000L
  plan$spec$methods <- "support"
  plan$spec$sensitivity <- key
  plan$spec$output_dir <- file.path(output, "packets", key)
  plan$spec$settings <- setNames(list(list(lambda = .5, baseline_profile = "stable")), key)
  plan$tasks <- expand.grid(replicate_id = 1:2000, scenario_id = c("H0", "H1"),
    setting_id = key, KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  plan$tasks$task_id <- paste(key, plan$tasks$scenario_id,
                            sprintf("%05d", plan$tasks$replicate_id), sep = "__")
  plan$tasks$packet_id <- paste0("unit_", plan$tasks$task_id)
  if (key %in% c("kappa_030", "kappa_070")) {
    plan$tasks$conduct_id <- paste0("unit_conduct_", key, "_", plan$tasks$replicate_id)
  }
  plan$signature <- paste0("unit_", key, "_signature")
  plan$plan_id <- paste0("unit_", key, "_plan")
  plan$streams <- list()
  plan$unit_test <- TRUE
  plan
}
plans <- setNames(lapply(keys, build_plan), keys)
assigned <- unit$.supp_assignments(plans, preview)
check("all 14 cells have 2000 unique global task identities",
  nrow(assigned) == 28000L, !anyDuplicated(assigned$task_id),
  !anyDuplicated(assigned$packet_id),
  length(table(paste(assigned$setting_id, assigned$scenario_id))) == 14L,
  all(table(paste(assigned$setting_id, assigned$scenario_id)) == 2000L),
  identical(as.integer(table(factor(assigned$batch_id, levels = 1:120))),
    c(rep(400L, 20L), rep(200L, 100L))))
first <- assigned[assigned$batch_id == 1L, , drop = FALSE]
check("paired dispatch interleaves H0 then H1 for each replicate",
  identical(first$scenario_id, rep(c("H0", "H1"), 200L)),
  identical(as.integer(first$replicate_id), rep(1:200, each = 2L)),
  identical(first$conduct_id[seq.int(1L, 399L, by = 2L)],
            first$conduct_id[seq.int(2L, 400L, by = 2L)]))
check("repeat assignment has identical frozen task/index prefixes",
  identical(assigned, unit$.supp_assignments(plans, preview)))
bad_plans <- plans
bad_plans[[2L]]$tasks$packet_id[1L] <- plans[[1L]]$tasks$packet_id[1L]
fails(unit$.supp_assignments(bad_plans, preview))
bad_preview <- preview; bad_preview$replicate_last[1L] <- 199L
fails(unit$.supp_assignments(plans, bad_preview))
bad_plans <- plans; bad_plans[[1L]]$tasks <- bad_plans[[1L]]$tasks[-1L, ]
fails(unit$.supp_assignments(bad_plans, preview))
check("duplicate missing and overlapping task assignments rejected", TRUE)

# Existing scientific configuration routing, without constructing a patient or
# calling a prediction/analysis function.
scientific <- lapply(keys, function(key) {
  task <- ns$.aim1_task(plans[[key]], key, "H1", 1L)
  ns$.aim1_config(plans[[key]], task)
})
names(scientific) <- keys
check("sensitivity keys reach the unchanged scientific configuration",
  scientific$kappa_030$kappa == .30,
  scientific$kappa_070$kappa == .70,
  scientific$rho_min_025$rho_min == .25,
  identical(scientific$no_truncation$weight_truncation, FALSE),
  identical(scientific$omit_x5$source_covariates, paste0("X", c(1:4, 6L))),
  identical(scientific$omit_x5$covariates, paste0("X", 1:6)),
  scientific$historical_minus_020$historical_logit_shift == -.20,
  scientific$historical_plus_020$historical_logit_shift == .20,
  all(vapply(scientific, function(z) z$M == 155L && z$n_H == 300L &&
    z$alpha_star == .05, logical(1))))

# Immutable, explicitly synthetic study metadata exercises read/resume/collect
# without asserting a genuine handoff. Public prepare already rejected this
# temporary review; all direct calls below stay in the private unit scope.
source_fixture <- file.path(temporary, "unit_controller_source.txt")
writeLines("unit metadata source, not deployed code", source_fixture)
unit$.supp_sources <- function() normalizePath(source_fixture)
dir.create(output); dir.create(file.path(output, "plans"))
plan_paths <- file.path(output, "plans", paste0(keys, ".rds"))
for (i in seq_along(plans)) saveRDS(plans[[i]], plan_paths[i])
unit$.supp_csv(preview, file.path(output, "batch_schedule.csv"))
unit$.supp_csv(assigned, file.path(output, "requested_tasks.csv"))
unit$.supp_csv(data.frame(rng_state = character()), file.path(output, "rng_schedule.csv"))
unit$.aim1_rcc_json(config, file.path(output, "configuration.json"))
frozen <- list(schema = "tsahec_supplementary_study_v1", config = config,
  plan_files = unit$.supp_fp(plan_paths), source = unit$.supp_fp(source_fixture),
  inputs = unit$.supp_fp(source_fixture),
  files = unit$.supp_fp(file.path(output, c("configuration.json", "batch_schedule.csv",
    "requested_tasks.csv", "rng_schedule.csv"))), runtime = ns$.aim1_runtime(),
  unit_test = TRUE)
frozen$signature <- unit$.supp_sig(frozen)
saveRDS(frozen, file.path(output, "frozen.rds"))
unit$.aim1_rcc_json(list(status = "prepared_not_started", batches = 120L,
  scenario_analyses = 28000L, component_states = 256000L,
  study_signature = frozen$signature), file.path(output, "preparation.json"))
study <- unit$.supp_read(output)
check("synthetic frozen metadata read without qualifying a public run",
  identical(study$frozen$unit_test, TRUE), nrow(study$tasks) == 28000L)
saveRDS(list(unit_test = TRUE, patients_generated = 0L), file.path(output, "prepare_failure.rds"))
fails(unit$.supp_read(output), "preparation did not finish")
stopifnot(file.rename(file.path(output, "prepare_failure.rds"),
  file.path(output, "prepare_failure.rds.preserved_by_unit_test")))
stopifnot(file.rename(file.path(output, "preparation.json"), file.path(output, "preparation.unit_preserved")))
fails(unit$.supp_read(output), "preparation did not finish")
stopifnot(file.rename(file.path(output, "preparation.unit_preserved"), file.path(output, "preparation.json")))
check("unfinished prepare cannot launch even when a frozen RDS exists", TRUE)
bad <- frozen; bad$config$R <- 1999L
bad$signature <- unit$.supp_sig(bad[setdiff(names(bad), "signature")])
saveRDS(bad, file.path(output, "frozen.rds"))
fails(unit$.supp_read(output)); saveRDS(frozen, file.path(output, "frozen.rds"))
original_source_bytes <- readBin(source_fixture, "raw", n = file.info(source_fixture)$size)
writeLines("changed unit source", source_fixture); fails(unit$.supp_read(output))
writeBin(original_source_bytes, source_fixture)
schedule_file <- file.path(output, "batch_schedule.csv")
schedule_bytes <- readBin(schedule_file, "raw", n = file.info(schedule_file)$size)
writeLines("changed manifest", schedule_file); fails(unit$.supp_read(output))
writeBin(schedule_bytes, schedule_file)
check("frozen configuration source and manifest drift rejected", TRUE)

reference_rows <- fixture$supplementary_controller_fixture$rows
shared_fields <- c("planning_ess", "n_cc_plan", "ess_op", "n_e_final", "n_cc_final",
  "checkpoint_index", "n_e_op", "n_cc_op", "overshoot_e", "overshoot_cc", "lock_index",
  "n_e_lock", "n_cc_lock", "n_locked_ec", "recruitment_evaluable")
unit_rows <- function(plan, task) {
  row <- reference_rows[reference_rows$scenario_id == task$scenario_id &
    reference_rows$method == "support", , drop = FALSE]
  stopifnot(nrow(row) == 1L)
  if (!is.null(task$conduct_id) && !is.na(task$conduct_id)) {
    h0 <- reference_rows[reference_rows$scenario_id == "H0" &
      reference_rows$method == "support", , drop = FALSE]
    row[shared_fields] <- h0[shared_fields]
  }
  for (name in c("task_id", "packet_id", "setting_id", "scenario_id", "replicate_id")) {
    row[[name]] <- task[[name]]
  }
  row$plan_id <- plan$plan_id
  row$conduct_id <- if (is.null(task$conduct_id)) NA_character_ else task$conduct_id
  row$lambda <- .5; row$baseline_profile <- "stable"; row$sensitivity <- plan$spec$sensitivity
  row$test_only <- TRUE; row$unit_test <- TRUE
  rownames(row) <- NULL
  row
}
unit_receipt <- function(plan, task, signature, path) {
  rows <- unit_rows(plan, task)
  saved <- list(schema = "tsahec_aim1_rcc_packet_v1", status = "completed",
    study_signature = signature, plan_signature = plan$signature,
    task_id = task$task_id, packet_id = task$packet_id,
    method_records = rows, component_states = plan$streams[[task$task_id]],
    elapsed_seconds = 0, unit_test = TRUE)
  conduct_path <- ns$.aim1_shared_conduct_path(plan, task)
  if (!is.null(conduct_path)) {
    dir.create(dirname(conduct_path), recursive = TRUE, showWarnings = FALSE)
    if (!file.exists(conduct_path)) saveRDS(list(schema = "unit_only_conduct_metadata",
      conduct_id = task$conduct_id), conduct_path)
    saved$shared_conduct <- list(conduct_id = task$conduct_id,
      md5 = unname(tools::md5sum(conduct_path)))
  }
  saved$signature <- unit$.supp_sig(saved)
  dir.create(path, recursive = TRUE, showWarnings = FALSE)
  saveRDS(saved, file.path(path, "completion.rds"))
  rows
}
fake <- new.env(parent = ns)
fake$validate_aim1_plan <- function(plan) invisible(TRUE)
fake$.aim1_rcc_recheck <- function() invisible(TRUE)
computed <- list()
real_compute <- unit$.supp_compute_packet
unit$.supp_compute_packet <- function(engine, plan, task, path, signature) {
  computed[[length(computed) + 1L]] <<- task
  unit_receipt(plan, task, signature, path)
}
first <- assigned[assigned$batch_id == 1L, , drop = FALSE]
for (i in 1:399) {
  task <- ns$.aim1_task(plans$kappa_030, first$setting_id[i], first$scenario_id[i], first$replicate_id[i])
  unit_receipt(plans$kappa_030, task, frozen$signature,
    unit$.aim1_rcc_packet_path(plans$kappa_030, task))
}
last <- ns$.aim1_task(plans$kappa_030, first$setting_id[400L], first$scenario_id[400L], first$replicate_id[400L])
interrupted <- unit$.aim1_rcc_packet_path(plans$kappa_030, last)
dir.create(interrupted, recursive = TRUE)
saveRDS(list(unit_test = TRUE, incomplete = TRUE), file.path(interrupted, "partial.rds"))
completed_files <- list.files(plans$kappa_030$spec$output_dir,
  pattern = "^completion[.]rds$", recursive = TRUE, full.names = TRUE)
completed_hashes <- tools::md5sum(completed_files)
conduct_files <- list.files(file.path(plans$kappa_030$spec$output_dir, "shared_conduct"),
  pattern = "[.]rds$", full.names = TRUE)
conduct_hashes <- tools::md5sum(conduct_files)
unit$.supp_run_batch(study, 1L, fake)
check("paired resume skips 399 receipts and continues original H1 task",
  length(computed) == 1L, computed[[1L]]$scenario_id == "H1",
  computed[[1L]]$replicate_id == 200L,
  identical(completed_hashes, tools::md5sum(completed_files)),
  identical(conduct_hashes, tools::md5sum(conduct_files)),
  length(Sys.glob(paste0(interrupted, ".interrupted-*"))) == 1L)
unit$.supp_run_batch(study, 1L, fake)
status <- unit$supplementary_rcc_status(output)
check("complete paired batch does not rerun and status uses 400 analyses",
  length(computed) == 1L, status$completed[1L] == 400L,
  status$checkpoint[1L] == "completed", all(status$completed[-1L] == 0L),
  all(status$remaining[2:20] == 400L), all(status$remaining[21:120] == 200L))
lock <- file.path(output, "batches", "batch_001", "execution.lock")
dir.create(lock)
fails(unit$.supp_run_batch(study, 1L, fake), "lock")
unlink(lock, recursive = TRUE)
check("second active batch worker is rejected", length(computed) == 1L)

task <- ns$.aim1_task(plans$kappa_030, first$setting_id[1L], first$scenario_id[1L], first$replicate_id[1L])
path <- unit$.aim1_rcc_packet_path(plans$kappa_030, task)
saved_file <- file.path(path, "completion.rds"); receipt <- readRDS(saved_file)
bad <- receipt; bad$study_signature <- "foreign-study"
bad$signature <- unit$.supp_sig(bad[setdiff(names(bad), "signature")])
saveRDS(bad, saved_file)
fails(unit$.supp_read_completion(path, plans$kappa_030, task, frozen$signature))
saveRDS(receipt, saved_file)
conduct_path <- ns$.aim1_shared_conduct_path(plans$kappa_030, task)
cache_bytes <- readBin(conduct_path, "raw", n = file.info(conduct_path)$size)
saveRDS(list(unit_test = TRUE, changed_cache = TRUE), conduct_path)
fails(unit$.supp_read_completion(path, plans$kappa_030, task, frozen$signature), "cache")
writeBin(cache_bytes, conduct_path)
check("foreign receipt and changed shared-conduct cache rejected", TRUE)

# Invoke the real lightweight error path, with a pure injected error before any
# scientific computation. It must retain a failure, not assign phi2=0.
unit$.supp_compute_packet <- real_compute
broken <- new.env(parent = fake)
broken$.aim1_build_packet <- function(...) stop("unit software failure before patient generation")
fails(unit$.supp_run_batch(study, 21L, broken), "unit software failure")
failed_task <- assigned[assigned$batch_id == 21L, , drop = FALSE][1L, ]
failed_task <- ns$.aim1_task(plans$rho_min_025, failed_task$setting_id,
  failed_task$scenario_id, failed_task$replicate_id)
failed_path <- unit$.aim1_rcc_packet_path(plans$rho_min_025, failed_task)
failure <- readRDS(file.path(failed_path, "failure.rds"))
status <- unit$supplementary_rcc_status(output)
check("software error is preserved and stops without statistical nonrejection",
  failure$status == "execution_error", identical(failure$statistical_decision_assigned, FALSE),
  !file.exists(file.path(failed_path, "completion.rds")),
  status$failed[21L] == 1L, status$completed[21L] == 0L)
fails(unit$.supp_run_batch(study, 21L, fake), "failed packet")

exports <- 0L
fake$summarize_aim1_tables <- function(records, tasks) {
  exports <<- exports + 1L
  stopifnot(nrow(records) == 28000L, nrow(tasks) == 28000L,
    all(records$unit_test), !anyDuplicated(records$packet_id))
  # Reporting formulas have separate saved-data tests. This stub isolates the
  # controller's 28,000-row completion and atomic-export contract.
  list(sensitivity = expand.grid(sensitivity = keys, scenario_id = c("H0", "H1"),
         unit_test = TRUE, stringsAsFactors = FALSE),
       lock_timing = data.frame(kappa = c(.30, .70), unit_test = TRUE),
       status = data.frame(table = c("sensitivity", "lock_timing"),
         execution_status = "complete", unit_test = TRUE))
}
fails(unit$.supp_collect(study, fake), "Incomplete")
requested <- read.csv(file.path(output, "task_status.csv"), stringsAsFactors = FALSE)
check("incomplete collection preserves requested denominator and refuses tables",
  nrow(requested) == 28000L, sum(requested$status == "completed") == 400L,
  sum(requested$status == "execution_error") == 1L,
  exports == 0L, !dir.exists(file.path(output, "tables")))

# Complete reporting is a private synthetic-row fixture. No missing trial is
# executed, and its data stay marked test_only/unit_test.
stopifnot(file.rename(file.path(failed_path, "failure.rds"),
  file.path(failed_path, "failure.rds.preserved_by_unit_test")))
real_read_completion <- unit$.supp_read_completion
unit$.supp_read_completion <- function(path, plan, task, signature) {
  data.frame(task_id = task$task_id, packet_id = task$packet_id,
    plan_id = plan$plan_id, method = "support", scenario_id = task$scenario_id,
    setting_id = task$setting_id, replicate_id = task$replicate_id,
    test_only = TRUE, unit_test = TRUE, stringsAsFactors = FALSE)
}
real_status <- unit$supplementary_rcc_status
unit$supplementary_rcc_status <- function(output_dir) data.frame(batch_id = 1:120,
  completed = preview$scenario_analyses, failed = 0L, remaining = 0L,
  elapsed_seconds = 0, checkpoint = "completed")
read_rows <- unit$.supp_read_completion
unit$.supp_read_completion <- function(path, plan, task, signature) {
  row <- read_rows(path, plan, task, signature)
  row$packet_id <- "unit_duplicate_packet"
  row
}
fails(unit$.supp_collect(study, fake), "duplicate")
unit$.supp_read_completion <- function(path, plan, task, signature) {
  row <- read_rows(path, plan, task, signature)
  if (task$replicate_id == 1L) row$method <- "matching"
  row
}
fails(unit$.supp_collect(study, fake), "foreign")
unit$.supp_read_completion <- read_rows
check("duplicate and foreign method rows cannot enter final collection",
  exports == 0L, !dir.exists(file.path(output, "tables")))

diagnostics <- 0L
unit$summarize_supplementary_diagnostics <- function(...) {
  diagnostics <<- diagnostics + 1L
  list(tableS3_fallback_limits = data.frame(unit_test = TRUE),
    tableS4_bootstrap_se = data.frame(unit_test = TRUE),
    status = data.frame(execution_status = "complete", unit_test = TRUE))
}
unit$.supp_collect(study, fake)
table_files <- list.files(file.path(output, "tables"), full.names = TRUE)
table_hashes <- tools::md5sum(table_files)
collection_hash <- tools::md5sum(file.path(output, "collection.rds"))
unit$.supp_collect(study, fake)
rows <- read.csv(file.path(output, "method_records.csv"), stringsAsFactors = FALSE)
check("complete synthetic export has S2/S5 cell coverage and retains test labels",
  nrow(rows) == 28000L, all(rows$test_only), all(rows$unit_test),
  nrow(read.csv(file.path(output, "tables", "tableS2_sensitivity.csv"))) == 14L,
  nrow(read.csv(file.path(output, "tables", "tableS5_lock_timing.csv"))) == 2L)
check("completed collection is idempotent with unchanged saved hashes",
  exports == 1L, diagnostics == 1L,
  identical(table_hashes, tools::md5sum(table_files)),
  identical(collection_hash, tools::md5sum(file.path(output, "collection.rds"))))
unit$.supp_read_completion <- real_read_completion
unit$supplementary_rcc_status <- real_status

# Private prepare round-trip. The engine below returns only synthetic metadata
# and opaque placeholder strings; it calls no RNG or scientific function. A
# real validator would reject these unit-only plans. Public qualification has
# not been replaced, and the temporary public review remains unfinished.
for (name in c("method_records.csv", "task_status.csv")) {
  unit$.supp_csv(data.frame(unit_test = TRUE), file.path(primary, name))
}
unit$.supp_csv(data.frame(rng_state = "unit_placeholder_prior_not_a_stream"),
  file.path(primary, "rng_schedule.csv"))
unit$.aim1_rcc_json(list(unit_test = TRUE), file.path(primary, "configuration.json"))
unit$.supp_csv(data.frame(unit_test = TRUE), file.path(review, "workflow", "trial_records.csv"))
older_reservation <- file.path(temporary, "older_64_reservations.csv")
unit$.supp_csv(data.frame(rng_state = paste0("UNIT_PLACEHOLDER_OLD_", 1:64)), older_reservation)
empty_fp <- unit$.supp_fp(character())
primary_frozen <- list(schema = "tsahec_aim1_rcc_study_v1",
  config = list(expected = config$expected, R = 2000L,
    validation_review_dir = config$validation_review_dir, validation_dir = config$validation_dir,
    prior_rng_schedule_files = older_reservation),
  source = empty_fp, files = empty_fp, plan_files = empty_fp, unit_test = TRUE)
primary_frozen$signature <- unit$.supp_sig(primary_frozen)
primary_receipt <- list(study_signature = primary_frozen$signature,
  requested_packets = 16000L, completed_packets = 16000L, method_rows = 56000L,
  files = unit$.supp_fp(file.path(primary, c("configuration.json", "method_records.csv",
    "task_status.csv", "rng_schedule.csv"))), unit_test = TRUE)
primary_receipt$signature <- unit$.supp_sig(primary_receipt)
saveRDS(primary_frozen, file.path(primary, "frozen.rds"))
saveRDS(primary_receipt, file.path(primary, "collection.rds"))
stopifnot(length(unit$.supp_check_primary(config)) == 7L)
bad <- primary_frozen; bad$config$validation_dir <- file.path(review, "another_workflow")
bad$signature <- unit$.supp_sig(bad[setdiff(names(bad), "signature")])
bad_receipt <- primary_receipt; bad_receipt$study_signature <- bad$signature
bad_receipt$signature <- unit$.supp_sig(bad_receipt[setdiff(names(bad_receipt), "signature")])
saveRDS(bad, file.path(primary, "frozen.rds"))
saveRDS(bad_receipt, file.path(primary, "collection.rds"))
fails(unit$.supp_check_primary(config), "original primary")
saveRDS(primary_frozen, file.path(primary, "frozen.rds"))
saveRDS(primary_receipt, file.path(primary, "collection.rds"))
check("primary collection must identify the same original validation workflow", TRUE)
fake$.aim1_rcc_prior_files <- character()
inherited <- unit$.supp_priors(config, fake)
check("prior registry inherits older primary reservations outside result root",
  older_reservation %in% inherited,
  file.path(primary, "rng_schedule.csv") %in% inherited,
  file.path(unit$.supplementary_root, "provenance/local_test_rng_schedule.csv") %in% inherited)
stopifnot(file.rename(older_reservation, paste0(older_reservation, ".unit_preserved")))
fails(unit$.supp_priors(config, fake), "missing")
stopifnot(file.rename(paste0(older_reservation, ".unit_preserved"), older_reservation))

real_priors <- unit$.supp_priors
unit$.supp_priors <- function(config, engine, reserved = character()) {
  c(file.path(primary, "rng_schedule.csv"), reserved)
}
prepared_inputs <- list()
metadata_engine <- new.env(parent = fake)
metadata_engine$prepare_aim1_plan <- function(input) {
  key <- input$sensitivity
  prepared_inputs[[length(prepared_inputs) + 1L]] <<- input
  plan <- build_plan(key)
  plan$spec$output_dir <- input$output_dir
  plan$spec$master_seed <- input$master_seed
  plan$test_only <- FALSE
  plan$validation_status <- "passing"
  # unit_test stays TRUE and the source qualification stays supplied_debug;
  # this is deliberately not a valid public formal plan.
  size <- if (key %in% keys[1:2]) 28000L else 40000L
  plan$rng_schedule <- data.frame(sensitivity = key,
    rng_state = paste0("UNIT_PLACEHOLDER_NOT_RNG_", key, "_", seq_len(size)),
    unit_test = TRUE, stringsAsFactors = FALSE)
  plan
}
prepared_output <- file.path(temporary, "metadata_prepare")
prepared_config <- unit$supplementary_rcc_config(review, primary, prepared_output, seeds)
unit$.supp_prepare(prepared_config, metadata_engine, source_fixture)
prepared_study <- unit$.supp_read(prepared_output)
prepared_status <- jsonlite::read_json(file.path(prepared_output, "preparation.json"), simplifyVector = TRUE)
check("private preparation freezes exactly seven plans and declared task budgets",
  length(prepared_inputs) == 7L, nrow(prepared_study$tasks) == 28000L,
  nrow(prepared_study$schedule) == 120L, prepared_status$component_states == 256000L,
  prepared_status$executed_analyses == 0L)
for (i in seq_along(prepared_inputs)) {
  expected <- if (i == 1L) character() else file.path(prepared_output, "plans",
    paste0(keys[seq_len(i - 1L)], "_rng_schedule.csv"))
  stopifnot(all(expected %in% prepared_inputs[[i]]$prior_rng_schedule_files))
}
check("each new plan checks all earlier reserved supplementary schedules", TRUE)
fails(unit$.supp_prepare(prepared_config, metadata_engine, source_fixture), "new supplementary")

failing_engine <- new.env(parent = metadata_engine)
failing_engine$validate_aim1_plan <- function(...) stop("unit returned-plan validation failure")
failed_prepare_output <- file.path(temporary, "metadata_prepare_failure")
failed_prepare_config <- unit$supplementary_rcc_config(review, primary, failed_prepare_output, seeds)
fails(unit$.supp_prepare(failed_prepare_config, failing_engine, source_fixture), "returned-plan")
failure <- readRDS(file.path(failed_prepare_output, "prepare_failure.rds"))
reservation <- file.path(failed_prepare_output, "plans", "kappa_030_rng_schedule.csv")
check("returned plan validation failure preserves its schedule reservation",
  failure$current_key == "kappa_030", identical(failure$reserved_schedules, reservation),
  file.exists(reservation), nrow(read.csv(reservation)) == 28000L,
  !file.exists(file.path(failed_prepare_output, "frozen.rds")),
  failure$patients_generated == 0L)
unit$.supp_priors <- real_priors

uncertain <- data.frame(unresolved_n = c(0L, 1L), rejection_mcse_pp = c(.5, .6), rejection_pct = c(5, 5),
  rejection_lower_pct = c(5, 5), rejection_upper_pct = c(5, 5.05))
formatted <- unit$.supp_sensitivity_output(uncertain)
check("unresolved sensitivity decisions retain bounds without a point MCSE",
  formatted$rejection_mcse_pp[1L] == .5, is.na(formatted$rejection_mcse_pp[2L]),
  formatted$rejection_pct[1L] == 5, is.na(formatted$rejection_pct[2L]),
  identical(formatted$rejection_lower_pct, uncertain$rejection_lower_pct),
  identical(formatted$rejection_upper_pct, uncertain$rejection_upper_pct))

check("controller checks preserve caller RNG",
  identical(before_rng, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL))
cat("Controller checks completed:", length(checks), "\n")
cat("Patients, trials, bootstrap and RCC jobs executed: 0.\n")
