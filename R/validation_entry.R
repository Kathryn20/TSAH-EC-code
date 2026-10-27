# Formal entry readiness only in this batch: the production calibration winner
# does not exist. Debug execution has a separate entry and cannot override this.

# Purpose: gate formal independent validation before streams or data exist.
# Inputs: actual selection, optional frozen bundle/calibration evidence, optional
# NEW audit directory. Output: structured readiness with zero formal executions.
# Source: manuscript 3862145 Supplement S2, selected-rule freeze before validation.
run_independent_validation <- function(calibration_selection, frozen_bundle = NULL,
                                        calibration_evidence = NULL, output_dir = NULL) {
  result <- check_validation_readiness(calibration_selection, frozen_bundle,
                                       calibration_evidence)
  if (isTRUE(result$ready)) {
    stop("Formal validation execution is not enabled by this finite workflow batch.",
         call. = FALSE)
  }
  result$formal_trial_executions <- 0L
  result$streams_allocated <- FALSE
  result$patient_data_generated <- FALSE
  result$formal_validation_status <- "not_performed"
  if (!is.null(output_dir)) {
    path <- .complete_audit_directory(output_dir, must_be_new = TRUE)
    if (!dir.create(path, recursive = TRUE)) stop("Cannot create formal readiness audit directory.")
    jsonlite::write_json(result, file.path(path, "readiness.json"), pretty = TRUE,
      auto_unbox = TRUE, na = "null", null = "null", digits = 16)
  }
  result
}
