# Current formal readiness plus one predeclared R20 independent workflow debug.
# Usage: Rscript scripts/run_batch6_debug.R NEW_ROOT [resume]
started <- proc.time()[["elapsed"]]
source("R/load_validation_debug.R")
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else file.path("results", "batch6_debug",
  format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC"))
resume <- length(args) == 2L && identical(args[[2L]], "resume")
if (length(args) > 2L || (length(args) == 2L && !resume)) stop("Use NEW_ROOT [resume].")
root <- .complete_audit_directory(root, must_be_new = !resume)
if (!resume) dir.create(root, recursive = TRUE)

# This check precedes fixture preparation, stream allocation and data generation.
selection_path <- "results/batch5_debug/20261026_batch5/selection.json"
selection <- jsonlite::read_json(selection_path, simplifyVector = TRUE)
formal_readiness <- run_independent_validation(selection)
if (isTRUE(formal_readiness$ready)) {
  stop("This finite debug entry cannot dispatch formal validation.")
}
jsonlite::write_json(formal_readiness, file.path(root, "formal_readiness.json"),
  pretty = TRUE, auto_unbox = TRUE, null = "null", na = "null", digits = 16)
cat("Formal readiness:", formal_readiness$status, "; formal trial executions: 0\n")

prep_started <- proc.time()[["elapsed"]]
plan_file <- file.path(root, "prepared_debug_plan.rds")
if (resume) {
  if (!file.exists(plan_file)) stop("Resume requires the original prepared plan.")
  plan <- readRDS(plan_file)
  preparation_elapsed <- NA_real_
} else {
  bundle <- make_validation_debug_fixture()
  source_files <- sort(unique(c(list.files("R", pattern = "\\.R$", full.names = TRUE),
    "scripts/run_batch6_debug.R", "examples/run_independent_validation_debug.R")))
  plan <- prepare_validation_debug(bundle, R = 20L, master_seed = 20261028L,
    validation_id = "batch6_validation_debug_20261027", source_files = source_files)
  saveRDS(plan, plan_file, version = 3L)
  preparation_elapsed <- proc.time()[["elapsed"]] - prep_started
}
result <- run_validation_debug(plan, file.path(root, "validation_debug"),
  resume = resume, progress = function(records, task) {
    cat("Progress:", task$task_id, "completed", sum(records$status == "completed"),
        "/", nrow(records), "\n")
    flush.console()
  })
jsonlite::write_json(list(status = "completed", formal_readiness = formal_readiness$status,
  formal_trial_executions = 0L, validation_debug_trial_executions = nrow(result$records),
  debug_classification = result$classification$debug_classification,
  formal_validation_status = "not_validated", preparation_elapsed_sec = preparation_elapsed,
  invocation_elapsed_sec = proc.time()[["elapsed"]] - started,
  manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
  formal_calibration_run = FALSE, formal_validation_run = FALSE,
  interpretation = "One unselected, uncalibrated manuscript fixture; workflow evidence only."),
  file.path(root, "driver_completion.json"), pretty = TRUE, auto_unbox = TRUE,
  null = "null", na = "null", digits = 16)
writeLines(capture.output(sessionInfo()), file.path(root, "session_info.txt"))
cat("Validation debug:", result$classification$debug_classification, "\nAudit:", root, "\n")
