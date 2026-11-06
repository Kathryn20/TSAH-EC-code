# Local identities, adapters and mocked orchestration; no actual Stage2 pilot.
scripts <- c("tests/test_pilot_source_oracle.R","tests/test_pilot_bootstrap_precision.R",
             "tests/test_pilot8_interfaces.R","tests/test_precision_controller.R")
for(script in scripts) {
  cat("\nRunning",script,"\n")
  output <- system2(file.path(R.home("bin"),"Rscript"),shQuote(script),stdout=TRUE,stderr=TRUE)
  cat(paste(output,collapse="\n"),"\n")
  status <- attr(output,"status")
  if(!is.null(status)&&status!=0L) stop("Failed Batch8 suite: ",script)
}
cat("\nBatch8 local pilot implementation checks passed; no precision certification.\n")
