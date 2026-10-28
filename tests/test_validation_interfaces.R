# Readiness gating, loader separation and minimal repeat-engine interface guards.
# No trial runner is invoked by this test.
source("R/load_validation_debug.R")
checks <- 0L
check <- function(x, label) {
  checks <<- checks + 1L
  if (!isTRUE(x)) stop("Validation-interface check failed: ", label)
}
rejects <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
check(!exists("prepare_calibration_candidates", mode = "function"), "loader excludes candidate construction")
check(!exists("run_hybrid_calibration_debug", mode = "function"), "loader excludes calibration controller")
check(identical(tail(names(formals(prepare_trial_batch)), 3L),
                 c("calibration_context", "validation_context", "production_context")),
      "historical contexts retain their order before the appended production context")
check(is.null(formals(prepare_trial_batch)$validation_context), "validation context defaults to NULL")
selection <- jsonlite::read_json("results/batch5_debug/20261026_batch5/selection.json",
                                simplifyVector = TRUE)
trap_names <- c("make_complete_trial_streams", "generate_stage1_cohort",
  "generate_stage2_baselines", "make_stage2_reservoir", "prepare_simulation_scenario",
  "simulate_complete_trial", "make_validation_debug_fixture")
saved <- setNames(lapply(trap_names, get, envir = .GlobalEnv), trap_names)
set.seed(991228L); before <- .Random.seed; kind <- RNGkind()
for (name in trap_names) assign(name, function(...) stop("unexpected_rng_or_data_call"), envir = .GlobalEnv)
formal_dir <- tempfile("validation_formal_readiness_unit_")
result <- tryCatch(run_independent_validation(selection, output_dir = formal_dir), error = identity)
for (name in trap_names) assign(name, saved[[name]], envir = .GlobalEnv)
check(!inherits(result, "error") && result$status == "not_ready_no_selected_rule",
      "actual null selection stops formal entry before all generation traps")
check(result$formal_trial_executions == 0L && !result$streams_allocated && !result$patient_data_generated,
      "formal readiness records zero executions and no allocated data")
check(identical(before, .Random.seed) && identical(kind, RNGkind()), "formal entry leaves RNG unchanged")
readiness <- jsonlite::read_json(file.path(formal_dir, "readiness.json"), simplifyVector = TRUE)
check(identical(readiness$selected_candidate_id, NULL) && readiness$formal_trials_executed == 0,
      "readiness audit retains true NULL and zero formal counts")
check(rejects(run_independent_validation(selection, output_dir = formal_dir)), "formal audit cannot overwrite existing folder")
unlink(formal_dir, recursive = TRUE)

bundle <- make_validation_debug_fixture()
plan <- prepare_validation_debug(bundle, R = 1L, validation_id = "unit_validation_context",
  source_files = "R/validation/validation_entry.R", unit_test = TRUE)
ctx <- plan$batch$validation_context
prepare_context <- function(context = ctx, phase = "validation_debug", calibration = NULL) {
  prepare_trial_batch(bundle$target_rule, bundle$design_spec, bundle$scenario_specs,
    phase, data.frame(profile_id = "unit_test_validation_context", R = 1L,
      B = 50L, B_boot = 100L), 20261028L, calibration_context = calibration,
    validation_context = context, source_files = "R/validation/validation_entry.R")
}
check(isTRUE(.batch4_validate(prepare_context())), "proper validation context validates")
bad <- ctx; bad$target_rule_id <- "foreign_planning_map"
check(rejects(prepare_context(bad)), "mapping identity cannot be substituted")
bad <- ctx; bad$schema <- "tsah_calibration_context_v1"
check(rejects(prepare_context(bad)), "calibration context cannot masquerade as validation")
bad <- ctx; bad$rng_schedule$phase <- "calibration_debug"
check(rejects(prepare_context(bad)), "validation schedule requires explicit validation namespace")
bad <- ctx; bad$rng_schedule$rng_state[1L] <- bad$rng_schedule$rng_state[2L]
check(rejects(prepare_context(bad)), "actual streams must match audit rows")
check(rejects(prepare_context(phase = "workflow")), "old workflow rejects validation context")
check(rejects(prepare_context(calibration = ctx)), "calibration and validation contexts cannot be combined")
check(identical(plan$budget$B, bundle$implementation_spec$B) &&
      identical(plan$budget$B_boot, bundle$implementation_spec$B_boot),
      "B and bootstrap settings follow frozen implementation, not caller override")
check(identical(bundle$target_rule$calibration_status, "not_calibrated") &&
      identical(bundle$formal_validation_status, "not_performed"),
      "planning integrity artifact and debug freeze never become a certificate")
cat("Validation-interface checks passed:", checks, "; no trial calls.\n")
