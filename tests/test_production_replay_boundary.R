# Pure replay qualification contracts: saved rows, mocked dispatch, no draws.
source("R/load_simulation.R")
args <- commandArgs(TRUE)
if (length(args) != 1L || dir.exists(args[[1L]]) || file.exists(args[[1L]])) {
  stop("Supply one NEW boundary-check output directory.")
}
dir.create(args[[1L]], recursive = TRUE)
local({
  out <- args[[1L]]; checks <- 0L; calls <- 0L; source_checks <- 0L
  check <- function(ok, label) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Production/replay boundary: ", label)
  }
  old_port <- Sys.getenv("R_PARALLEL_PORT", unset = NA_character_)
  Sys.setenv(R_PARALLEL_PORT = "11000")
  on.exit(if (is.na(old_port)) Sys.unsetenv("R_PARALLEL_PORT") else
    Sys.setenv(R_PARALLEL_PORT = old_port), add = TRUE)
  invisible(loadNamespace("parallel"))
  before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  kind <- RNGkind()
  original_source_check <- .simulation_replay_source_check
  on.exit(assign(".simulation_replay_source_check", original_source_check, .GlobalEnv), add = TRUE)
  assign(".simulation_replay_source_check", function(run_spec) {
    source_checks <<- source_checks + 1L
    original_source_check(run_spec)
  }, .GlobalEnv)
  root <- "results/production_p1_fix/20261028_p1/local_tests/adapter_contract_attempt01/synthetic_mock_batch_NOT_FORMAL_EVIDENCE/representative_audits"
  files <- list.files(root, "^replicate\\.rds$", recursive = TRUE, full.names = TRUE)
  stopifnot(length(files) == 1L)
  hashes <- tools::md5sum(files)
  projection <- readRDS(files[[1L]])
  check(identical(projection$run_type, "single_complete_trial_debug") &&
    identical(projection$production_execution$mode, "formal_calibration"),
    "saved unit audit supplies the actual debug-shaped formal projection")
  mock <- function(...) { calls <<- calls + 1L; list(run_status = "mock_contract_only") }
  rejects <- function(value, label) {
    error <- tryCatch(.simulation_replay_dispatch(value, "unused", mock), error = identity)
    check(inherits(error, "error") &&
      grepl("production provenance", conditionMessage(error), fixed = TRUE), label)
  }
  rejects(projection, "formal projection rejected before even a stale source check")
  changed <- projection; changed$production_execution <- NULL
  rejects(changed, "formal batch phase remains a guard if production envelope is absent")
  changed <- projection; changed$run_spec$batch_phase <- NULL
  rejects(changed, "retained formal envelope remains a guard if phase is absent")
  changed <- projection; changed$production_execution$mode <- "formal_validation"
  rejects(changed, "validation projection rejected")
  changed <- projection; changed$run_spec$batch_phase <- NULL
  changed$production_execution <- "malformed"
  rejects(changed, "malformed production metadata rejected")
  changed$production_execution <- list(mode = "calibration_handoff_debug")
  rejects(changed, "missing production qualification rejected")
  changed$production_execution <- list(mode = "unknown", test_only = TRUE)
  rejects(changed, "unknown production mode rejected")
  check(calls == 0L && source_checks == 0L, "all disallowed cases stop before source/RNG/kernel")
  legacy <- readRDS("results/complete_trial_debug/seed_20261026/replicate.rds")
  .simulation_replay_dispatch(legacy, "unused", mock)
  check(calls == 1L && source_checks == 1L, "ordinary historical debug replay remains accepted")
  debug <- legacy
  debug$production_execution <- list(mode = "calibration_handoff_debug", test_only = TRUE)
  debug$run_spec$batch_phase <- "calibration_handoff_debug"
  .simulation_replay_dispatch(debug, "unused", mock)
  check(calls == 2L && source_checks == 2L, "explicit nonformal handoff-debug provenance remains accepted")
  check(identical(hashes, tools::md5sum(files)) &&
    identical(before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL) &&
    identical(kind, RNGkind()), "saved audit and caller RNG unchanged")
  report <- list(status = "passed", checks = checks, mock_dispatches = calls,
    actual_trial_kernel_executions = 0L, patient_generations = 0L,
    bootstrap_draws = 0L, formal_calibration_executions = 0L, formal_validation_executions = 0L,
    qualification = "unit_contract_no_formal_evidence", original_projection_md5 = as.list(hashes))
  jsonlite::write_json(report, file.path(out, "test_result.json"), pretty = TRUE, auto_unbox = TRUE)
  cat("Production/replay boundary checks passed:", checks, "; actual kernels/formal executions: 0.\n")
})
