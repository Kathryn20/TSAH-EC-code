#!/usr/bin/env Rscript
# Read the original Validation launch environment; no trial/plan loading or RNG.
args <- commandArgs(TRUE)
if (length(args) != 2L || !args[[1L]] %in% c("paths", "check")) {
  stop("Use runtime_environment.R paths|check VALIDATION_REVIEW.")
}
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Use the accepted RCC library containing jsonlite.")
review <- normalizePath(path.expand(args[[2L]]), mustWork = TRUE)
configuration <- file.path(review, "launcher", "launch_configuration.json")
saved <- jsonlite::read_json(configuration, simplifyVector = TRUE)
safe_string <- function(x) is.character(x) && length(x) == 1L && !is.na(x) &&
  nzchar(x) && !grepl("[\r\n]", x)
if (!safe_string(saved$rscript) || !startsWith(saved$rscript, "/") ||
    !file.exists(saved$rscript) || !safe_string(saved$R_LIBS_USER) ||
    !identical(saved$review_dir, review)) {
  stop("Original Validation runtime metadata is missing or belongs to another review.")
}
if (args[[1L]] == "paths") {
  cat(saved$rscript, "\n", saved$R_LIBS_USER, "\n", sep = "")
} else {
  actual <- normalizePath(file.path(R.home("bin"), "Rscript"), mustWork = TRUE)
  if (!identical(actual, normalizePath(saved$rscript, mustWork = TRUE)) ||
      !identical(Sys.getenv("R_LIBS_USER"), saved$R_LIBS_USER)) {
    stop("The supplementary process must reuse the original Validation Rscript and R library.")
  }
  if (!requireNamespace("tsahec", quietly = TRUE) ||
      !identical(getFromNamespace(".tsahec_package_provenance", "tsahec")()$source_commit,
        "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51")) {
    stop("Use the unchanged accepted b5ae76e tsahec installation.")
  }
  cat("PASS: original Validation Rscript/library and accepted b5ae76e package.\n")
}
