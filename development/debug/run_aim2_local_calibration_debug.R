# Fixed finite workflow check. Run from the maintained project root.
# Ten new random complete trials total; interruption/resume uses the same task.
source("user/aim2_calibration.R")
args <- commandArgs(trailingOnly = TRUE)
output <- if (length(args)) args[[1L]] else "results/aim2_local_calibration/20261110_local01"
if (file.exists(output)) stop("Use a new audit directory.")
set.seed(710041L)
caller_rng <- .Random.seed
started <- proc.time()[["elapsed"]]
input <- aim2_calibration_config(output_dir = output, seed = 2026111017L,
  n_S = 70L, r_L = 20L, r_U = 50L, p0 = .45, p1 = .60,
  experimental_prior = c(1, 1), control_prior = c(4.5, 5.5),
  M_range = 155:162, eta_grid = .91, theta_U_grid = .50,
  n_H = 300L, lambda = .50, kappa = .50,
  R_calibration = 5L, B = 20L, B_boot = 30L)
planning_start <- proc.time()[["elapsed"]]
plan_dir <- prepare_aim2_calibration(input)
planning_seconds <- proc.time()[["elapsed"]] - planning_start
plan <- readRDS(file.path(plan_dir, "calibration_plan.rds"))
stopifnot(length(plan$preparation$shortlist_ids) == 1L,
  all(vapply(plan$scenarios, function(s) s$n_H == 300L, logical(1))),
  all(plan$candidate_mappings$x == 21:49),
  plan$candidate_mappings$M[plan$candidate_mappings$x == 36L] == 162L,
  plan$candidate_mappings$M[plan$candidate_mappings$x == 42L] == 155L,
  any(plan$candidate_mappings$M == 0L), identical(caller_rng, .Random.seed))
interrupted <- tryCatch(run_aim2_calibration(plan_dir, progress = function(records, task) {
  if (sum(records$status == "completed") >= 1L) stop("prespecified_debug_pause_after_one_checkpoint")
}), error = identity)
stopifnot(inherits(interrupted, "error"),
          grepl("prespecified_debug_pause_after_one_checkpoint", conditionMessage(interrupted)))
partial <- read_aim2_calibration(plan_dir)
stopifnot(partial$status == "incomplete_execution", partial$debug_trials == 1L,
          is.null(partial$selected_candidate_id), identical(caller_rng, .Random.seed))
checkpoint_files <- list.files(file.path(plan_dir, "workflow", "candidates"),
  pattern = "[.]rds$", full.names = TRUE, recursive = TRUE)
checkpoint_files <- checkpoint_files[grepl("/trials/", checkpoint_files, fixed = TRUE)]
stopifnot(length(checkpoint_files) == 1L)
first_hash <- tools::md5sum(checkpoint_files)
run_start <- proc.time()[["elapsed"]]
result <- run_aim2_calibration(plan_dir, resume = TRUE)
resume_seconds <- proc.time()[["elapsed"]] - run_start
stopifnot(identical(first_hash, tools::md5sum(checkpoint_files)),
  result$debug_trials == 10L, result$status == "no_admissible_design",
  is.null(result$selected_candidate_id), is.null(result$selected_mapping),
  is.null(result$frozen_design), result$test_only,
  result$formal_calibration_trials == 0L, result$formal_validation_trials == 0L,
  identical(caller_rng, .Random.seed))
records <- read.csv(file.path(plan_dir, "workflow", "trial_records.csv"))
stopifnot(nrow(records) == 10L, all(records$status == "completed"),
  all(table(records$scenario_id) == 5L), all(records$n_s == 70L),
  all(records$n_new == records$n_s + records$n_e + records$n_cc),
  any(records$stage2_started), !anyNA(records$phi_pos))
checkpoint_files <- list.files(file.path(plan_dir, "workflow", "candidates"),
  pattern = "[.]rds$", full.names = TRUE, recursive = TRUE)
checkpoint_files <- checkpoint_files[grepl("/trials/", checkpoint_files, fixed = TRUE)]
complete_hashes <- tools::md5sum(checkpoint_files)
second_start <- proc.time()[["elapsed"]]
again <- run_aim2_calibration(plan_dir, resume = TRUE)
completed_resume_seconds <- proc.time()[["elapsed"]] - second_start
stopifnot(identical(complete_hashes, tools::md5sum(checkpoint_files)),
          identical(result, again), identical(caller_rng, .Random.seed))
search <- readRDS(file.path(plan_dir, "workflow", "search_spec.rds"))
stopifnot(nrow(search$rng_schedule) == 110L, !anyDuplicated(search$rng_schedule$rng_state),
  all(vapply(search$shared_reservoirs$H0, function(r) nrow(r$historical) == 300L, logical(1))))
representatives <- list.files(file.path(plan_dir, "workflow", "candidates"),
  pattern = "^replicate[.]rds$", full.names = TRUE, recursive = TRUE)
stopifnot(length(representatives) == 2L)
for (path in representatives) {
  trial <- readRDS(path)
  stopifnot(nrow(trial$data$stage1) == 70L,
    sum(trial$data$stage1$Y) == trial$record$x,
    identical(trial$record$stage1_generation, "conditional_Bernoulli_given_generated_baselines"))
}
for (id in names(search$batches)) {
  manifest <- readRDS(file.path(plan_dir, "workflow", "candidates", id, "checkpoint.rds"))
  stopifnot(all(manifest$attempts == 1L))
}
runtime <- data.frame(planning_seconds = planning_seconds, resume_seconds = resume_seconds,
  completed_resume_seconds = completed_resume_seconds,
  total_seconds = proc.time()[["elapsed"]] - started,
  new_random_trials = 10L, formal_calibration_trials = 0L, formal_validation_trials = 0L)
write.csv(runtime, file.path(plan_dir, "workflow_debug_runtime.csv"), row.names = FALSE)
writeLines(c("PASS flat inputs reached the same fixed candidate maps and H0/H1 scenarios.",
  "PASS 10 requested/completed random complete trials, H0/H1 each 5.",
  "PASS actual Stage 1 x equals the sum of generated responses in representative audits.",
  "PASS interrupted after one checkpoint, resumed the other nine; all attempts equal one.",
  "PASS completed resume made no new trial executions and preserved checkpoint bytes.",
  "PASS all 110 component RNG states are distinct and caller RNG is unchanged.",
  "PASS no winner under the unchanged MC targets; zero formal calibration/validation."),
  file.path(plan_dir, "workflow_debug_checks.txt"))
source_dir <- file.path(plan_dir, "source_snapshot")
dir.create(source_dir)
for (path in plan$source_fingerprints$path) {
  relative <- substring(path, nchar(.aim2_calibration_root) + 2L)
  target <- file.path(source_dir, relative)
  dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
  stopifnot(file.copy(path, target))
}
print(result$calibration_summary, row.names = FALSE)
print(runtime, row.names = FALSE)
cat("PASS complete local Calibration debug and resume.\nAudit:", plan_dir, "\n")
