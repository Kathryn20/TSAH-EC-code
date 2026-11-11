# Pure constructed records and metadata only. No RNG scheduler, patient,
# complete trial, bootstrap, calibration or validation execution is called.
source("R/common/runtime_support.R")
source("R/simulation/simulation_summary.R")
source("R/simulation/simulation_replicates.R")
source("R/simulation/simulation_audit.R")

local({
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Reporting qualification check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) {
    inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  }
  set.seed(710061L)
  caller_rng <- .Random.seed
  root <- tempfile("reporting-qualification-")
  stopifnot(dir.create(root))
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  records <- data.frame(task_id = c("synthetic_H0", "synthetic_H1"),
    phase = "workflow", scenario_id = c("H0", "H1"),
    profile_id = "unit_test_metadata_only", rule_id = "synthetic_unqualified_rule",
    status = "completed", path = "stage1_futility", stage2_started = FALSE,
    phi_pos = 0L, phi2 = NA_integer_, stage1_positive = 0L, stage2_positive = 0L,
    n_s = 70L, n_e = 0L, n_cc = 0L, n_new = 70L,
    true_ate = c(0, .15), ci_available = FALSE, test_only = TRUE)
  pilot <- summarize_trial_records(records)$groups
  check(all(pilot$test_only) && all(pilot$calibration_status == "not_calibrated") &&
          all(pilot$validation_status == "not_performed"), "pilot labels unchanged")
  legacy <- records[, setdiff(names(records), "test_only")]
  check(identical(summarize_trial_records(legacy)$groups, pilot),
        "missing legacy pilot flag cannot imply formal execution")

  numeric_fields <- names(pilot)[vapply(pilot, is.numeric, logical(1))]
  variants <- list(workflow = records, calibration = records, validation = records)
  for (phase in c("calibration", "validation")) {
    current <- records
    current$phase <- phase
    current$test_only <- FALSE
    variants[[phase]] <- current
    summary <- summarize_trial_records(current)$groups
    check(!any(summary$test_only) && identical(summary[numeric_fields], pilot[numeric_fields]),
          paste("formal phase keeps all descriptive arithmetic:", phase))
    check(all(summary$calibration_status == if (phase == "validation") "calibrated" else "not_calibrated") &&
            all(summary$validation_status == if (phase == "validation") "pending_assessment" else "not_performed"),
          paste("summary does not issue a scientific acceptance:", phase))
    no_flag <- current[, setdiff(names(current), "test_only")]
    check(rejects(summarize_trial_records(no_flag)), paste("formal phase requires explicit flag:", phase))
  }
  for (flag in list(NA, 0L, c(TRUE, FALSE))) {
    bad <- records; bad$test_only <- flag
    check(rejects(summarize_trial_records(bad)), "malformed or inconsistent record flags rejected")
  }
  bad <- variants$validation; bad$test_only <- TRUE
  check(rejects(summarize_trial_records(bad)), "debug records cannot enter a formal summary")
  bad <- records; bad$test_only <- FALSE
  check(rejects(summarize_trial_records(bad)), "a workflow flag cannot be promoted to formal")

  for (phase in names(variants)) {
    current <- variants[[phase]]
    output <- file.path(root, phase); stopifnot(dir.create(output))
    result <- list(records = current, output_dir = output, timings = .batch4_empty_timing(),
      batch = list(phase = phase, test_only = phase == "workflow",
        calibration_status = if (phase == "validation") "calibrated" else "not_calibrated",
        batch_signature = "synthetic_metadata_only",
        rng_schedule = data.frame(rng_state = character())),
      manifest = list(runtime = list(), status = "completed"))
    write_trial_batch_tables(result)
    status <- jsonlite::read_json(file.path(output, "run_status.json"))
    check(identical(status$test_only, phase == "workflow") &&
            status$calibration_status == result$batch$calibration_status,
          paste("saved status uses actual outer batch qualification:", phase))
    check(status$validation_status == if (phase == "validation") "pending_assessment" else "not_performed",
          paste("saved status leaves assessment to its controller:", phase))
    check(status$requested == 2L && status$completed == 2L && status$failed == 0L,
          paste("qualification correction preserves counts:", phase))
    bad <- result; bad$records$test_only <- !result$batch$test_only
    check(rejects(write_trial_batch_tables(bad)), paste("batch and row flags must agree:", phase))
  }
  check(identical(caller_rng, .Random.seed), "metadata tests preserve caller RNG")
  cat("Reporting qualification checks passed:", checks,
      "; synthetic records only, zero random trials or formal executions.\n")
})
