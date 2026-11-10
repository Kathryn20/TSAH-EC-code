# Explicit fixture workflow check. No formal Calibration or Validation is run.
source("user/aim2_validation.R")
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else "results/aim2_local_validation/20261110_local01"
debug_seed <- if (length(args) >= 2L) as.integer(args[[2L]]) else 2026111029L
if (file.exists(root)) stop("Use a new audit directory.")
stopifnot(dir.create(root, recursive = TRUE))
root <- normalizePath(root, mustWork = TRUE)
set.seed(710051L)
caller <- .Random.seed
started <- proc.time()[["elapsed"]]
input <- aim2_validation_config(output_dir = file.path(root, "no_qualified_rule"),
  seed = 2026111027L, R_validation = 5000L,
  calibration_evidence = "results/aim2_local_calibration/20261110_local01/calibration_output.rds")
stopped <- tryCatch(prepare_aim2_validation(input), error = identity)
stopifnot(inherits(stopped, "tsah_validation_not_ready"))
refusal <- read_aim2_validation(stopped$output_dir)
stopifnot(refusal$formal_validation_trials == 0L, refusal$debug_trials == 0L,
  !refusal$streams_allocated, !refusal$patient_data_generated, identical(.Random.seed, caller),
  !file.exists(file.path(stopped$output_dir, "validation_user_plan.rds")))
fixture <- make_aim2_validation_fixture(
  "results/aim2_local_calibration/20261110_local01/calibration_plan.rds",
  "candidate-c38c81ddcca7dbff")
stopifnot(fixture$implementation_spec$B == 20L, fixture$implementation_spec$B_boot == 30L,
  fixture$test_only, fixture$not_selected, fixture$not_calibrated,
  identical(.Random.seed, caller))
fixture_path <- file.path(root, "frozen_fixture.rds")
saveRDS(fixture, fixture_path, version = 3L)
rejected <- tryCatch(prepare_aim2_validation(aim2_validation_config(
  file.path(root, "fixture_refused_by_primary"), seed = 2026111028L,
  frozen_design = fixture_path)), error = identity)
stopifnot(inherits(rejected, "tsah_validation_not_ready"), identical(.Random.seed, caller))
prepared_start <- proc.time()[["elapsed"]]
debug_dir <- prepare_aim2_validation_debug(aim2_validation_config(
  output_dir = file.path(root, "fixture_workflow"), seed = debug_seed,
  R_validation = 5L, frozen_design = fixture_path))
prepare_seconds <- proc.time()[["elapsed"]] - prepared_start
stopifnot(!file.exists(file.path(debug_dir, "workflow")), identical(.Random.seed, caller))
interrupted <- tryCatch(run_aim2_validation_debug(debug_dir, progress = function(records, task) {
  if (sum(records$status == "completed") >= 1L) stop("prespecified_validation_pause_after_one_checkpoint")
}), error = identity)
stopifnot(inherits(interrupted, "error"),
          grepl("prespecified_validation_pause_after_one_checkpoint", conditionMessage(interrupted)))
partial <- read_aim2_validation(debug_dir)
stopifnot(partial$status == "incomplete_execution", partial$debug_trials == 1L,
          partial$formal_validation_trials == 0L, identical(.Random.seed, caller))
checkpoint <- list.files(file.path(debug_dir, "workflow", "trials", "trials"),
  full.names = TRUE, pattern = "[.]rds$")
stopifnot(length(checkpoint) == 1L)
first_hash <- tools::md5sum(checkpoint)
run_started <- proc.time()[["elapsed"]]
result <- run_aim2_validation_debug(debug_dir, resume = TRUE)
resume_seconds <- proc.time()[["elapsed"]] - run_started
stopifnot(result$debug_trials == 10L, result$formal_validation_trials == 0L,
  result$status == "completed", !result$formal_ready, result$test_only,
  result$classification == "not_performed", result$formal_validation_status == "not_performed",
  is.null(result$selected_candidate_id), identical(.Random.seed, caller),
  identical(first_hash, tools::md5sum(checkpoint)))
inner <- readRDS(file.path(debug_dir, "workflow", "validation_plan.rds"))
stopifnot(inner$budget$R == 5L, inner$budget$B == 20L, inner$budget$B_boot == 30L,
  identical(inner$frozen_bundle, fixture), nrow(inner$rng_schedule) == 110L,
  !anyDuplicated(inner$rng_schedule$rng_state),
  !any(inner$rng_schedule$rng_state %in% fixture$provenance$calibration_rng_states))
records <- read.csv(file.path(debug_dir, "workflow", "trial_records.csv"))
stopifnot(nrow(records) == 10L, all(records$status == "completed"),
  all(table(records$scenario_id) == 5L), all(records$n_s == 70L),
  all(records$n_new == records$n_s + records$n_e + records$n_cc),
  any(records$stage2_started), !anyNA(records$phi_pos))
original <- readRDS(fixture$provenance$calibration_search_path)
for (scenario in c("H0", "H1")) {
  for (rep in as.character(1:5)) {
    stopifnot(!identical(inner$shared_reservoirs[[scenario]][[rep]]$historical,
                        original$shared_reservoirs[[scenario]][[rep]]$historical),
      !identical(inner$shared_reservoirs[[scenario]][[rep]]$trial_candidates,
                 original$shared_reservoirs[[scenario]][[rep]]$trial_candidates))
  }
}
manifest_path <- file.path(debug_dir, "workflow", "trials", "checkpoint.rds")
manifest <- readRDS(manifest_path)
stopifnot(all(manifest$attempts == 1L))
checkpoints <- list.files(file.path(debug_dir, "workflow", "trials", "trials"),
  full.names = TRUE, pattern = "[.]rds$")
hashes <- tools::md5sum(checkpoints)
second_started <- proc.time()[["elapsed"]]
again <- run_aim2_validation_debug(debug_dir, resume = TRUE)
completed_resume_seconds <- proc.time()[["elapsed"]] - second_started
stopifnot(identical(result, again), identical(hashes, tools::md5sum(checkpoints)),
          identical(caller, .Random.seed))
representatives <- list.files(file.path(debug_dir, "workflow", "trials", "representative_audits"),
  pattern = "^replicate[.]rds$", full.names = TRUE, recursive = TRUE)
stopifnot(length(representatives) == 2L)
for (p in representatives) {
  trial <- readRDS(p)
  stopifnot(sum(trial$data$stage1$Y) == trial$record$x,
            identical(trial$target_rule, fixture$target_rule))
}
table8 <- export_table8(records, file.path(root, "table8_fixture"))
stopifnot(all(table8$table$joint_validation_classification == "not_performed"))
runtime <- data.frame(prepare_seconds = prepare_seconds, resume_seconds = resume_seconds,
  completed_resume_seconds = completed_resume_seconds,
  total_seconds = proc.time()[["elapsed"]] - started,
  new_debug_validation_trials = 10L, new_calibration_trials = 0L,
  formal_validation_trials = 0L)
write.csv(runtime, file.path(root, "workflow_debug_runtime.csv"), row.names = FALSE)
writeLines(c("PASS primary no-winner and fixture cases stop before RNG/patients.",
  "PASS explicitly chosen fixture inherits full map, scenarios, B20 and bootstrap30.",
  paste("PASS ten new complete fixture trials, H0/H1 each five, independent seed", debug_seed),
  "PASS all 110 states are distinct and avoid original calibration states.",
  "PASS all historical/trial reservoirs differ from corresponding original samples.",
  "PASS interrupted after one checkpoint, resumed nine, then skipped all completed tasks.",
  "PASS completed checkpoint bytes unchanged and all attempts equal one.",
  "PASS caller RNG unchanged and the frozen rule remains identical.",
  "PASS fixture Table 8 classification is not_performed.",
  "Formal Calibration and Independent Validation execution counts are zero."),
  file.path(root, "workflow_debug_checks.txt"))
source_dir <- file.path(root, "source_snapshot")
for (p in inner$source_fingerprints$path) {
  relative <- substring(p, nchar(.aim2_validation_root) + 2L)
  target <- file.path(source_dir, relative)
  dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
  stopifnot(file.copy(p, target))
}
print(result$validation_summary, row.names = FALSE)
cat("Fixture classification:", result$debug_classification, "\n")
print(runtime, row.names = FALSE)
cat("PASS independent local fixture workflow and stopped primary entry.\nAudit:", root, "\n")
