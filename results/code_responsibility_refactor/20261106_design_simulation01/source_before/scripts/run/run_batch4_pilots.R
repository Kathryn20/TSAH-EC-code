# Predeclared finite pilot entry, not a simulation/calibration search controller.
# Usage: Rscript scripts/run/run_batch4_pilots.R NEW_ROOT [all|workflow|runtime] [resume]
started <- proc.time()[["elapsed"]]
source("R/load_simulation_pilots.R")
require_prototype_dependencies()
load_elapsed <- proc.time()[["elapsed"]] - started
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else file.path("results", "batch4_pilots",
  format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC"))
selection <- if (length(args) >= 2L) args[[2L]] else "all"
resume <- length(args) >= 3L && identical(args[[3L]], "resume")
if (length(args) > 3L || !selection %in% c("all", "workflow", "runtime") ||
    (length(args) >= 3L && !resume)) stop("Use ROOT [all|workflow|runtime] [resume].")
root <- .complete_audit_directory(root, must_be_new = !resume)
if (resume && !file.exists(file.path(root, "prepared_pilots.rds"))) {
  stop("Resume requires the original sealed preparation snapshot.")
}
if (!dir.exists(root)) dir.create(root, recursive = TRUE)
protected_roots <- c("results/fixed_input_prototype", "results/prototype_verification",
  "results/design_batch2", "results/complete_trial_debug", "results/complete_trial_verification")
protected_files <- sort(unique(unlist(lapply(protected_roots, function(p) {
  list.files(p, recursive = TRUE, full.names = TRUE, all.files = TRUE)
}))))
protected_files <- protected_files[!dir.exists(protected_files)]
history_path <- file.path(root, "protected_history_checksums.csv")
if (resume) {
  history <- utils::read.csv(history_path, stringsAsFactors = FALSE)
  if (!identical(history$file, protected_files) ||
      !identical(history$md5, unname(tools::md5sum(protected_files)))) {
    stop("Protected historical files differ from this pilot's initial snapshot.")
  }
  pilots <- readRDS(file.path(root, "prepared_pilots.rds"))
} else {
  history <- data.frame(file = protected_files, md5 = unname(tools::md5sum(protected_files)))
  utils::write.csv(history, history_path, row.names = FALSE)
  pilots <- prepare_batch4_pilots()
  saveRDS(pilots, file.path(root, "prepared_pilots.rds"), version = 3)
  jsonlite::write_json(list(master_seed = 20261026L,
    manuscript_commit = pilots$workflow$design_spec$manuscript_commit,
    workflow = list(H0_R = 20L, H1_R = 20L, B = 50L, B_boot = 100L),
    runtime = list(H0_R_per_profile = 5L, H1_R_per_profile = 5L,
      B = c(20L, 50L, 100L), B_boot = c(20L, 100L, 100L)),
    representative_task_ids = c("workflow__H0__workflow__00001", "workflow__H1__workflow__00001"),
    load_dependencies_elapsed_sec = load_elapsed,
    prepare_mapping_scenarios_schedule_elapsed_sec = pilots$preparation_elapsed_sec,
    environment = list(R = R.version.string, OS = unname(Sys.info()["sysname"]),
      release = unname(Sys.info()["release"]), architecture = R.version$arch,
      detected_cores = parallel::detectCores(), concurrency = 1L),
    manuscript_workflow_R100_B100_boot100_run = FALSE,
    mapping = "Existing single candidate M140, all16continuation paths; not formal140:200 search.",
    calibration_run = FALSE, independent_validation_run = FALSE,
    formal_simulation_run = FALSE), file.path(root, "pilot_plan.json"),
    pretty = TRUE, auto_unbox = TRUE, na = "null", digits = 16)
}
phases <- if (selection == "all") c("workflow", "runtime") else selection
for (phase in phases) {
  output <- file.path(root, phase)
  result <- run_trial_batch(pilots[[phase]], output,
    resume = resume && dir.exists(output), progress = function(records, task) {
      cat("Progress:", task$task_id, "completed", sum(records$status == "completed"),
          "/", nrow(records), "\n")
      flush.console()
    })
  write_trial_batch_tables(result)
  write_pilot_summary(result)
  cat("Completed", phase, "requested", nrow(result$records), "tasks\n")
}
history_unchanged <- identical(history$md5, unname(tools::md5sum(history$file)))
jsonlite::write_json(list(status = if (history_unchanged) "completed" else "history_changed",
  phases = phases, history_unchanged = history_unchanged,
  preparation_elapsed_sec = pilots$preparation_elapsed_sec,
  invocation_elapsed_sec = proc.time()[["elapsed"]] - started,
  calibrated = FALSE, independent_validation = FALSE),
  file.path(root, "driver_completion.json"), pretty = TRUE, auto_unbox = TRUE, digits = 16)
if (!history_unchanged) stop("Protected historical audit changed during pilot execution.")
cat("Pilot root:", root, "\n")
