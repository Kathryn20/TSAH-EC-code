# Finite search workflow debug; no formal calibration or validation is run here.
# Usage: Rscript scripts/run/run_batch5_debug.R NEW_DIRECTORY [resume]
started <- proc.time()[["elapsed"]]
source("R/load_calibration_debug.R")
require_prototype_dependencies()
args <- commandArgs(trailingOnly = TRUE)
path <- if (length(args)) args[[1L]] else file.path("results", "batch5_debug",
  format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC"))
resume <- length(args) == 2L && identical(args[[2L]], "resume")
if (length(args) > 2L || (length(args) == 2L && !resume)) {
  stop("Use NEW_DIRECTORY [resume].")
}
if (resume) {
  search <- readRDS(file.path(path, "search_spec.rds"))
  preparation_elapsed <- NA_real_
} else {
  prep_started <- proc.time()[["elapsed"]]
  search <- build_calibration_debug_inputs()
  preparation_elapsed <- proc.time()[["elapsed"]] - prep_started
}
result <- run_hybrid_calibration_debug(search, path, resume = resume,
  progress = function(records, task) {
    cat("Progress:", task$task_id, "candidate tasks completed",
        sum(records$status == "completed"), "/", nrow(records), "\n")
    flush.console()
  })
jsonlite::write_json(list(status = "completed", preparation_elapsed_sec = preparation_elapsed,
  invocation_elapsed_sec = proc.time()[["elapsed"]] - started,
  selected_candidate_id = result$selection$selected_candidate_id,
  selection_status = result$selection$status, real_trial_executions = nrow(result$records),
  manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
  interpretation = "Finite subgrid/debug budget; no formal calibration or independent validation.",
  formal_calibration_run = FALSE, independent_validation_run = FALSE),
  file.path(path, "driver_completion.json"), pretty = TRUE, auto_unbox = TRUE,
  null = "null", na = "null", digits = 16)
writeLines(capture.output(sessionInfo()), file.path(path, "session_info.txt"))
cat("Selection:", result$selection$status, "\nDebug audit:", normalizePath(path), "\n")
