# Formal fixed-rule validation entry. Readiness runs before plan execution;
# debug/unit fixtures have a separate entry and cannot override this gate.

# Purpose: gate formal independent validation before streams or data exist.
# Inputs: actual selection, optional frozen bundle/calibration evidence, optional
# NEW audit directory plus an explicit sealed plan. Output: zero-execution
# readiness when unavailable, or the independent fixed-rule execution result.
# Source: manuscript 3862145 Supplement S2, selected-rule freeze before validation.
run_independent_validation <- function(calibration_selection, frozen_bundle = NULL,
    calibration_evidence = NULL, output_dir = NULL, validation_plan = NULL,
    resume = FALSE, progress = NULL) {
  result <- check_validation_readiness(calibration_selection, frozen_bundle,
                                       calibration_evidence)
  if (isTRUE(result$ready)) {
    if (is.null(validation_plan)) {
      result$ready <- FALSE
      result$status <- "not_ready_missing_validation_plan"
      result$reasons <- "Supply an explicit sealed independent validation plan and budget; no default formal R/B/B_boot is chosen."
    } else {
      if (!exists(".validate_independent_validation_plan", mode = "function") ||
          !exists(".run_validation_dispatch", mode = "function")) {
        stop("Load R/load_validation.R before executing independent validation.", call. = FALSE)
      }
      .validate_independent_validation_plan(validation_plan)
      if (!identical(validation_plan$frozen_bundle, frozen_bundle) ||
          !identical(validation_plan$calibration_evidence,
            if (is.character(calibration_evidence)) readRDS(calibration_evidence) else calibration_evidence)) {
        stop("The supplied validation plan belongs to a different calibration evidence or frozen rule.", call. = FALSE)
      }
      if (is.null(output_dir)) stop("Formal validation requires an explicit output directory.", call. = FALSE)
      return(.run_validation_dispatch(validation_plan, output_dir, resume, progress))
    }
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
