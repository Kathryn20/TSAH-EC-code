# Local/mocked tests only; no actual calibration or validation Monte Carlo trials.
scripts <- c("tests/test_production_runtime.R", "tests/test_calibration_handoff.R",
             "tests/test_handoff_production.R")
for (script in scripts) {
  cat("\nRunning", script, "\n")
  output <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout=TRUE, stderr=TRUE)
  cat(paste(output,collapse="\n"),"\n")
  status <- attr(output,"status")
  if (!is.null(status) && status!=0L) stop("Failed Batch7 suite: ",script)
}
cat("\nBatch7 local handoff checks passed; no formal calibration/validation run.\n")
