# Run each finite suite in a clean R process, so a DGP loaded by another suite
# cannot hide an accidental design-only loader dependency.
scripts <- c("tests/test_design_interfaces.R",
             "tests/test_design_stage1_target.R",
             "tests/test_design_recruitment.R",
             "tests/test_prototype_data_source.R",
             "tests/test_prototype_ec.R",
             "tests/test_prototype_analysis.R",
             "tests/test_fixed_input_prototype.R",
             "tests/validate_target_size_planning.R",
             "tests/validate_section4.R")
for (script in scripts) {
  cat("\nRunning", script, "\n")
  output <- system2(file.path(R.home("bin"), "Rscript"), args = shQuote(script),
                    stdout = TRUE, stderr = TRUE)
  cat(paste(output, collapse = "\n"), "\n")
  status <- attr(output, "status")
  if (!is.null(status) && status != 0L) stop("Failed design suite: ", script)
}
cat("\nAll finite design and legacy checks passed. No calibration was run.\n")
