# Persist a reproducible finite test report. No operating-characteristic runs.
source("R/load_fixed_input_prototype.R")
require_prototype_dependencies()
path <- "results/prototype_verification"
dir.create(path, recursive = TRUE, showWarnings = FALSE)
messages <- character()
started <- proc.time()[["elapsed"]]
output <- capture.output(withCallingHandlers({
  source("tests/validate_target_size_planning.R", local = new.env(parent = globalenv()))
  source("tests/validate_section4.R", local = new.env(parent = globalenv()))
  source("tests/run_prototype_tests.R", local = new.env(parent = globalenv()))
}, message = function(m) {
  messages <<- c(messages, conditionMessage(m))
  invokeRestart("muffleMessage")
}))
patterns <- c(
  data_source = "Prototype data/source tests passed: ([0-9]+) checks",
  ec = "EC prototype component checks passed: ([0-9]+)",
  analysis = "Prototype final-analysis tests passed: ([0-9]+) checks",
  integration = "Fixed-input prototype integration tests passed: ([0-9]+) checks")
checks <- vapply(patterns, function(pattern) {
  line <- grep(pattern, output, value = TRUE)
  if (length(line) != 1L) stop("Missing or ambiguous test-suite result: ", pattern)
  as.integer(sub(pattern, "\\1", regmatches(line, regexpr(pattern, line))))
}, integer(1))
report <- list(
  purpose = "Finite unit/integration fixtures, not a simulation study",
  status = "passed", prototype_checks = as.list(checks),
  total_prototype_checks = sum(checks), legacy_planning_validations = "passed",
  elapsed_sec = proc.time()[["elapsed"]] - started,
  time = format(Sys.time(), tz = "America/Chicago", usetz = TRUE),
  expected_error_message_interpretation = paste(
    "The injected programming-defect fixture deliberately stops and saves a recovery snapshot;",
    "the test verifies that this is not converted into a statistical decision."),
  R = R.version.string)
writeLines(output, file.path(path, "test_output.txt"))
writeLines(messages, file.path(path, "expected_test_messages.txt"))
jsonlite::write_json(report, file.path(path, "verification.json"),
                     pretty = TRUE, auto_unbox = TRUE, digits = 16)
files <- c(list.files("R", pattern = "\\.R$", full.names = TRUE),
           list.files("tests", pattern = "\\.R$", full.names = TRUE),
           list.files("scripts", pattern = "\\.R$", full.names = TRUE))
utils::write.csv(data.frame(path = files, md5 = unname(tools::md5sum(files))),
                 file.path(path, "tested_source_checksums.csv"), row.names = FALSE)
cat(paste(output, collapse = "\n"), "\n")
cat("Verification report:", normalizePath(path), "\n")
