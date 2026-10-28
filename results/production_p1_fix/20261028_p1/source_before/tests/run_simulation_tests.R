# Finite single-trial unit/integration fixtures; no population replicate loop.
scripts <- c("tests/test_simulation_data.R", "tests/test_complete_trial.R",
             "tests/test_simulation_audit.R")
for (script in scripts) {
  cat("\nRunning", script, "\n")
  out <- system2(file.path(R.home("bin"), "Rscript"), args = shQuote(script),
                 stdout = TRUE, stderr = TRUE)
  cat(paste(out, collapse = "\n"), "\n")
  status <- attr(out, "status")
  if (!is.null(status) && status != 0L) stop("Failed single-trial suite: ", script)
}
cat("\nAll single-trial simulation fixtures passed; no operating characteristics estimated.\n")
