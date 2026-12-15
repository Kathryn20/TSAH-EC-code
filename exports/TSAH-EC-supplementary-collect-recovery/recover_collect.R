# Reporting-only recovery for the completed, frozen supplementary study.
# Never source this file into the installed tsahec namespace or frozen project.

.recovery_fixed_tasks <- function(raw, expected) {
  if (!is.data.frame(raw) || !is.data.frame(expected) ||
      !identical(names(raw), names(expected)) || nrow(raw) != 28000L ||
      nrow(expected) != 28000L || !is.character(raw$conduct_id) ||
      anyNA(raw$conduct_id)) stop("Unexpected original task-table structure.")
  blank <- raw$conduct_id == ""
  if (sum(blank) != 20000L || sum(!blank) != 8000L ||
      !identical(blank, is.na(expected$conduct_id))) {
    stop("Conduct missingness does not match the seven frozen plans.")
  }
  fixed <- raw
  fixed$conduct_id[blank] <- NA_character_
  difference <- all.equal(fixed, expected, check.attributes = FALSE, tolerance = 0)
  if (!isTRUE(difference)) {
    stop("Corrected task table differs from frozen plans: ", paste(difference, collapse = "; "))
  }
  fixed
}

.recovery_verify_collection <- function(api, study, status) {
  receipt <- readRDS(file.path(study$root, "collection.rds"))
  checks <- c(
    schema = identical(receipt$schema, "tsahec_supplementary_collection_v1"),
    signature = identical(receipt$signature,
      api$.supp_sig(receipt[setdiff(names(receipt), "signature")])),
    frozen_study = identical(receipt$study_signature, study$frozen$signature),
    requested = isTRUE(receipt$requested_analyses == 28000L),
    completed = isTRUE(receipt$completed_analyses == 28000L),
    files = identical(receipt$files, api$.supp_fp(receipt$files$path)),
    batches = nrow(status) == 120L && all(status$checkpoint == "completed") &&
      sum(status$completed) == 28000L && sum(status$failed) == 0L &&
      sum(status$remaining) == 0L
  )
  print(data.frame(check = names(checks), passed = unname(checks)), row.names = FALSE)
  stopifnot(all(checks))
  invisible(receipt)
}

.recovery_main <- function(args = commandArgs(TRUE)) {
  if (length(args) < 3L || !args[[1L]] %in% c("check", "collect") ||
      length(args) != if (args[[1L]] == "check") 3L else 4L) {
    stop("Usage: recover_collect.R check PROJECT RUN | collect PROJECT RUN NEW_AUDIT_DIR")
  }
  mode <- args[[1L]]
  project <- normalizePath(args[[2L]], mustWork = TRUE)
  run <- normalizePath(args[[3L]], mustWork = TRUE)
  api <- new.env(parent = globalenv())
  sys.source(file.path(project, "user", "supplementary_rcc.R"), envir = api)
  rng_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
    get(".Random.seed", .GlobalEnv) else NULL
  study <- api$.supp_read(run)
  status <- api$supplementary_rcc_status(run)
  if (nrow(status) != 120L || !identical(as.integer(status$batch_id), 1:120) ||
      any(status$checkpoint != "completed") || sum(status$completed) != 28000L ||
      sum(status$failed) != 0L || sum(status$remaining) != 0L) {
    stop("Require all 120 batches final-verified, 28000 completed and zero failed/remaining analyses.")
  }
  cat("PASS: 120 final-verified batches; 28000 completed analyses; zero execution errors.\n")
  stopifnot(identical(study$frozen$signature, "8bd5603dd5a4f1d50bc740d57aa47324"))

  # A completed recovery must be checked without invoking the old collector:
  # the old collector rewrites task_status.csv before checking an old receipt.
  if (file.exists(file.path(run, "collection.rds"))) {
    .recovery_verify_collection(api, study, status)
    cat("PASS: collection already exists and is verified; no collection repeated.\n")
    return(invisible(NULL))
  }
  if (file.exists(file.path(run, "tables")) || dir.exists(file.path(run, "collection.lock")) ||
      file.exists(file.path(run, "collection.lock"))) {
    stop("Preserve existing tables or collection lock; inspect before recovery.")
  }
  error_log <- file.path(run, "slurm", "collect-13412471.err")
  if (!file.exists(error_log) || !any(grepl(
      "Invalid or inconsistent Aim 1 shared conduct identity.",
      readLines(error_log, warn = FALSE), fixed = TRUE))) {
    stop("The original collect log does not establish the expected reporting failure.")
  }
  plans <- setNames(lapply(api$.supp_keys, function(key) api$.supp_plan(study, key)), api$.supp_keys)
  expected <- api$.supp_assignments(plans, study$schedule)
  corrected <- .recovery_fixed_tasks(study$tasks, expected)
  cat("PASS: only 20000 blank conduct IDs decoded to NA in memory; 8000 paired IDs retained.\n")
  cat("PASS: all task fields and row order match the seven original frozen plans.\n")
  if (mode == "check") {
    rng_after <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
      get(".Random.seed", .GlobalEnv) else NULL
    stopifnot(identical(rng_before, rng_after))
    cat("PASS: reporting recovery preflight; no files written, no trials/bootstrap or jobs executed.\n")
    return(invisible(NULL))
  }
  if (!nzchar(Sys.getenv("SLURM_JOB_ID"))) stop("Run collect recovery inside a Slurm allocation.")
  audit <- args[[4L]]
  if (file.exists(audit) || !dir.create(audit, recursive = TRUE)) stop("Use a new recovery audit directory.")
  preserve <- c(file.path(run, "task_status.csv"), error_log,
    file.path(run, "slurm", "collect-13412471.out"))
  preserve <- preserve[file.exists(preserve)]
  for (path in preserve) {
    copy <- file.path(audit, basename(path))
    if (!file.copy(path, copy, overwrite = FALSE) ||
        !identical(unname(tools::md5sum(path)), unname(tools::md5sum(copy)))) {
      stop("Cannot preserve old reporting/log file.")
    }
  }
  script <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
  if (length(script) != 1L) stop("Cannot identify the recovery adapter source.")
  if (!file.exists(script)) script <- gsub("~+~", " ", script, fixed = TRUE)
  recovery_files <- file.path(dirname(normalizePath(script, mustWork = TRUE)),
    c("recover_collect.R", "run.sh", "collect_recovery.sbatch", "SHA256SUMS"))
  stopifnot(all(file.exists(recovery_files)))
  adapter_audit <- file.path(audit, "adapter")
  stopifnot(dir.create(adapter_audit))
  for (path in recovery_files) {
    copy <- file.path(adapter_audit, basename(path))
    stopifnot(file.copy(path, copy, overwrite = FALSE),
      identical(unname(tools::md5sum(path)), unname(tools::md5sum(copy))))
  }
  writeLines(capture.output(sessionInfo()), file.path(audit, "sessionInfo.txt"))
  immutable_paths <- unique(c(file.path(run, c("frozen.rds", "preparation.json")),
    study$frozen$source$path, study$frozen$files$path,
    study$frozen$plan_files$path, study$frozen$inputs$path))
  before <- api$.supp_fp(immutable_paths)
  saveRDS(list(schema = "tsahec_supplementary_collect_recovery_v1",
    study_signature = study$frozen$signature, job_id = Sys.getenv("SLURM_JOB_ID"),
    correction = "conduct_id: 20000 empty strings to NA, in memory only",
    recovery_sources = api$.supp_fp(recovery_files),
    preserved_reporting_and_logs = api$.supp_fp(preserve),
    immutable_inputs = before), file.path(audit, "recovery_before.rds"))
  study$tasks <- corrected
  # Reuse the original authority checks, result readers, summarizer and exporter.
  engine <- api$.supp_engine(study$frozen$config)
  api$.supp_collect(study, engine)
  stopifnot(identical(before, api$.supp_fp(immutable_paths)))
  api$.supp_read(run)
  receipt <- .recovery_verify_collection(api, study, status)
  rng_after <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
    get(".Random.seed", .GlobalEnv) else NULL
  stopifnot(identical(rng_before, rng_after))
  saveRDS(list(status = "completed_reporting_only", collection = receipt,
    original_inputs_unchanged = TRUE, trials_executed = 0L,
    bootstrap_draws_executed = 0L, rng_unchanged = TRUE),
    file.path(audit, "recovery_completed.rds"))
  cat("PASS: S1-S5 and collection receipt saved; frozen inputs unchanged; trials/bootstrap executed: 0/0.\n")
}

if (sys.nframe() == 0L) .recovery_main()
