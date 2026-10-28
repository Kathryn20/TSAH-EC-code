# Run only the predeclared H0/H1 R20, B50/bootstrap100 workflow pilot.
# Optional arguments: NEW_ROOT [resume]. Run from repository root.
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else file.path("results", "batch4_pilots",
  paste0("workflow_", format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC")))
command <- c("scripts/run/run_batch4_pilots.R", root, "workflow",
             if (length(args) >= 2L) args[[2L]] else character())
status <- system2(file.path(R.home("bin"), "Rscript"), shQuote(command))
if (status != 0L) stop("Workflow pilot stopped; inspect its retained task/error snapshots.")
