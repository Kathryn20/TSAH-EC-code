# Exactly the authorized six-pair subgrid and R20/B50/bootstrap100 debug entry.
# Optional arguments: NEW_DIRECTORY [resume]. No alternative seeds or budgets.
args <- commandArgs(trailingOnly = TRUE)
status <- system2(file.path(R.home("bin"), "Rscript"),
  shQuote(c("scripts/run/run_batch5_debug.R", args)))
if (status != 0L) stop("Hybrid debug stopped; inspect retained search/error checkpoints.")
