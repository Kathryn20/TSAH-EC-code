# Only finite interface/fixture/replay tests. No workflow population pilot here.
scripts <- c("tests/test_simulation_summary.R", "tests/test_simulation_replicates.R",
             "tests/test_batch4_compatibility.R", "tests/test_simulation_pilot.R")
for (script in scripts) {
  cat("\nRunning", script, "\n")
  output <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script),
                    stdout = TRUE, stderr = TRUE)
  cat(paste(output, collapse = "\n"), "\n")
  status <- attr(output, "status")
  if (!is.null(status) && status != 0L) stop("Failed Batch 4 test suite: ", script)
}
cat("\nBatch 4 local checks passed. No design calibration or independent validation.\n")
