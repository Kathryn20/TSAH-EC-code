# Finite handoff/arithmetic/orchestration tests; no formal calibration/validation.
scripts <- c("tests/test_validation_frozen.R", "tests/test_validation_assessment.R",
             "tests/test_validation_controller.R", "tests/test_validation_interfaces.R")
for (script in scripts) {
  cat("\nRunning", script, "\n")
  output <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script),
                    stdout = TRUE, stderr = TRUE)
  cat(paste(output, collapse = "\n"), "\n")
  status <- attr(output, "status")
  if (!is.null(status) && status != 0L) stop("Failed Batch 6 suite: ", script)
}
cat("\nBatch 6 local implementation checks passed; no formal validation evidence.\n")
