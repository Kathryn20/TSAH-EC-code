# Runs current formal-readiness check (zero formal trials) plus the fixed R20
# H0/H1 workflow fixture. Optional arguments: NEW_ROOT [resume].
args <- commandArgs(trailingOnly = TRUE)
status <- system2(file.path(R.home("bin"), "Rscript"),
  shQuote(c("scripts/run/run_batch6_debug.R", args)))
if (status != 0L) stop("Validation debug stopped; inspect preserved readiness/checkpoints.")
