# Finite arithmetic, orchestration and shared-baseline fixtures only.
# No formal calibration, full search or independent validation is invoked.
scripts <- c("tests/test_calibration_candidates.R", "tests/test_calibration_selection.R",
             "tests/test_simulation_reservoir.R", "tests/test_calibration_controller.R")
for (script in scripts) {
  cat("\nRunning", script, "\n")
  output <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script),
                    stdout = TRUE, stderr = TRUE)
  cat(paste(output, collapse = "\n"), "\n")
  status <- attr(output, "status")
  if (!is.null(status) && status != 0L) stop("Failed Batch 5 suite: ", script)
}
cat("\nBatch 5 local implementation checks passed; no formal calibration/validation.\n")
