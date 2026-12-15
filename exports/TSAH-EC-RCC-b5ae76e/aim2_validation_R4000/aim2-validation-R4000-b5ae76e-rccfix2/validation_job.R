# Execute or inspect one already prepared independent-validation plan on RCC.
# Usage: Rscript --vanilla validation_job.R check|run|resume REVIEW_DIRECTORY
# Source this file to load helpers without loading tsahec or executing a trial.

validation_job_checksums <- function(directory) {
  manifest <- file.path(directory, "SHA256SUMS")
  if (!file.exists(manifest)) {
    stop("Missing SHA256SUMS in ", directory, call. = FALSE)
  }
  previous <- getwd()
  on.exit(setwd(previous), add = TRUE)
  setwd(directory)
  output <- system2("sha256sum", c("--quiet", "-c", "SHA256SUMS"),
                    stdout = TRUE, stderr = TRUE)
  status <- attr(output, "status")
  if (!is.null(status) && status != 0L) {
    stop("SHA256 verification failed in ", directory, "\n",
         paste(output, collapse = "\n"), call. = FALSE)
  }
  invisible(TRUE)
}

validation_job_claim <- function(review, mode) {
  launcher <- file.path(review, "launcher")
  if (!dir.exists(launcher)) stop("Missing launcher directory.", call. = FALSE)
  lock <- file.path(launcher, "execution.lock")
  if (!dir.create(lock, showWarnings = FALSE)) {
    stop("Validation execution lock exists. Inspect its owner and Slurm job before recovery: ",
         lock, call. = FALSE)
  }
  owner <- list(job_id = Sys.getenv("SLURM_JOB_ID"), pid = Sys.getpid(),
                host = Sys.info()[["nodename"]], mode = mode,
                started_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS6Z", tz = "UTC"))
  saveRDS(owner, file.path(lock, "owner.rds"), version = 3L)
  list(path = lock, owner = owner)
}

validation_job_release <- function(claim) {
  saved <- tryCatch(readRDS(file.path(claim$path, "owner.rds")),
                    error = function(error) NULL)
  if (identical(saved, claim$owner)) unlink(claim$path, recursive = TRUE)
  invisible(NULL)
}

validation_job_plan <- function(review) {
  validation_job_checksums(review)
  validation_job_checksums(file.path(review, "launcher"))
  if (!requireNamespace("tsahec", quietly = TRUE)) {
    stop("Load the accepted RCC tsahec installation.", call. = FALSE)
  }
  ns <- asNamespace("tsahec")
  expected_commit <- "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51"
  if (!identical(ns$.tsahec_package_provenance()$source_commit, expected_commit)) {
    stop("The installed package is not the frozen b5ae76e build.", call. = FALSE)
  }
  registry <- file.path(review, "rng_registry")
  if (!dir.exists(registry)) stop("Missing frozen RNG registry.", call. = FALSE)
  options(tsahec.rng_registry_root = registry)
  adapter <- new.env(parent = baseenv())
  sys.source(file.path(review, "budget_amendment.R"), envir = adapter)
  engine <- adapter$load_validation_budget_engine(file.path(review, "budget_amendment.rds"))
  plan <- readRDS(file.path(review, "validation_plan.rds"))
  preflight <- jsonlite::read_json(file.path(review, "preflight.json"), simplifyVector = TRUE)
  required <- c("status", "validation_id", "selected_candidate_id", "frozen_design_id",
                "M_at_42", "budget", "seed", "calibration_seed", "requested_trials",
                "component_states", "reused_states", "formal_validation_trials_executed",
                "bootstrap_draws_executed", "workflow_dir", "validation_plan_signature")
  if (!all(required %in% names(preflight))) stop("Incomplete preparation audit.", call. = FALSE)
  engine$.validate_independent_validation_plan(plan)
  expected_budget <- list(R = 4000L, B = 1000L, B_boot = 1000L)
  winner <- "candidate-2d3d32b16232d272"
  tasks <- plan$batch$tasks
  schedule <- plan$rng_schedule
  prior_files <- ns$.production_prior_rng_paths()
  prior <- unique(c(ns$.production_prior_states(prior_files),
                    plan$calibration_evidence$search_spec$rng_schedule$rng_state))
  target <- tsahec::query_target_size(plan$frozen_bundle$target_rule, 42L,
    expected_config = plan$frozen_bundle$design_spec$planning_config,
    expected_manuscript_commit = plan$frozen_bundle$manuscript_commit)
  checks <- c(
    identical(plan$budget, expected_budget),
    identical(plan$frozen_bundle$selection$selected_candidate_id, winner),
    identical(plan$calibration_evidence$selected_candidate_id, winner),
    identical(as.integer(target$M), 155L),
    identical(plan$output_dir, file.path(review, "workflow")),
    identical(preflight$status, "prepared_not_started"),
    identical(preflight$validation_id, plan$validation_id),
    identical(preflight$selected_candidate_id, winner),
    identical(preflight$frozen_design_id, plan$frozen_design_id),
    identical(preflight$workflow_dir, plan$output_dir),
    identical(preflight$validation_plan_signature, plan$validation_plan_signature),
    preflight$seed == plan$master_seed,
    preflight$calibration_seed == plan$calibration_evidence$search_spec$master_seed,
    plan$master_seed != plan$calibration_evidence$search_spec$master_seed,
    preflight$budget$R == 4000L, preflight$budget$B == 1000L,
    preflight$budget$B_boot == 1000L,
    preflight$requested_trials == 8000L, preflight$component_states == 88000L,
    preflight$reused_states == 0L,
    preflight$formal_validation_trials_executed == 0L,
    preflight$bootstrap_draws_executed == 0L,
    nrow(tasks) == 8000L, !anyDuplicated(tasks$task_id),
    setequal(tasks$scenario_id, c("H0", "H1")),
    all(table(tasks$scenario_id) == 4000L),
    nrow(schedule) == 88000L, !anyDuplicated(schedule$rng_state),
    setequal(schedule$scenario_id, c("H0", "H1")),
    all(table(schedule$scenario_id) == 44000L),
    all(schedule$phase == "validation"),
    !any(schedule$rng_state %in% prior),
    setequal(prior_files, plan$prior_rng_sources$path)
  )
  if (anyNA(checks) || !all(checks)) {
    stop("Validation preparation, frozen plan, budgets or RNG checks disagree.", call. = FALSE)
  }
  config_file <- file.path(review, "launcher", "launch_configuration.json")
  if (!file.exists(config_file)) stop("Missing launcher configuration.", call. = FALSE)
  config <- jsonlite::read_json(config_file, simplifyVector = TRUE)
  needed <- c("schema", "source_commit", "review_dir", "plan_path", "plan_md5",
              "validation_plan_signature", "frozen_design_id", "seed", "budget",
              "workflow_dir", "rscript", "R_LIBS_USER", "resources",
              "amendment_path", "amendment_md5")
  if (!all(needed %in% names(config)) ||
      !identical(config$schema, "tsahec_external_amended_validation_launcher_v1") ||
      !identical(config$source_commit, expected_commit) || !identical(config$review_dir, review) ||
      !identical(config$plan_path, file.path(review, "validation_plan.rds")) ||
      !identical(config$plan_md5, unname(tools::md5sum(file.path(review, "validation_plan.rds")))) ||
      !identical(config$amendment_path, file.path(review, "budget_amendment.rds")) ||
      !identical(config$amendment_md5, unname(tools::md5sum(config$amendment_path))) ||
      !identical(config$validation_plan_signature, plan$validation_plan_signature) ||
      !identical(config$frozen_design_id, plan$frozen_design_id) ||
      config$seed != plan$master_seed || config$budget$R != 4000L ||
      config$budget$B != 1000L || config$budget$B_boot != 1000L ||
      !identical(config$workflow_dir, plan$output_dir) ||
      !identical(config$rscript, normalizePath(file.path(R.home("bin"), "Rscript"), mustWork = TRUE)) ||
      !identical(config$R_LIBS_USER, Sys.getenv("R_LIBS_USER"))) {
    stop("Launcher configuration, plan or R environment changed.", call. = FALSE)
  }
  list(plan = plan, ns = ns, engine = engine, prior_state_count = length(prior), config = config)
}

validation_job_resume_check <- function(plan) {
  workflow <- plan$output_dir
  required <- c("validation_plan.rds", "frozen_design.rds", "calibration_evidence.rds",
                "validation_plan.json", "rng_schedule.csv", "scenario_truth.json")
  if (!dir.exists(workflow) || !all(file.exists(file.path(workflow, required)))) {
    stop("Resume requires the original initialized workflow. Preserve partial files for inspection.",
         call. = FALSE)
  }
  if (!identical(readRDS(file.path(workflow, "validation_plan.rds")), plan)) {
    stop("The workflow belongs to a different validation plan.", call. = FALSE)
  }
  failures <- list.files(workflow, pattern = "^validation_failure_[0-9]+[.]rds$",
                         full.names = TRUE)
  batch_dir <- file.path(workflow, "trials")
  if (dir.exists(batch_dir)) {
    if (!all(file.exists(file.path(batch_dir, c("batch_spec.rds", "checkpoint.rds"))))) {
      stop("Partial batch initialization requires inspection before resume.", call. = FALSE)
    }
    failures <- c(failures, list.files(file.path(batch_dir, "failures"),
                                      recursive = TRUE, full.names = TRUE))
  }
  if (length(failures)) {
    cat("Explicit resume retains", length(failures), "saved failure artifacts.\n")
  }
  invisible(TRUE)
}

validation_job_main <- function(args = commandArgs(TRUE)) {
  if (length(args) != 2L || !args[[1L]] %in% c("check", "run", "resume")) {
    stop("Usage: validation_job.R check|run|resume REVIEW_DIRECTORY", call. = FALSE)
  }
  mode <- args[[1L]]
  review <- normalizePath(args[[2L]], mustWork = TRUE)
  if (mode == "check" && dir.exists(file.path(review, "launcher", "execution.lock"))) {
    stop("An execution lock exists. Inspect its Slurm owner before preparing another launch.",
         call. = FALSE)
  }
  if (mode != "check") {
    if (!nzchar(Sys.getenv("SLURM_JOB_ID"))) {
      stop("Validation execution requires a Slurm allocation.", call. = FALSE)
    }
    threads <- Sys.getenv(c("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"))
    if (any(threads != "1")) stop("Use the frozen single-thread numeric environment.", call. = FALSE)
    claim <- validation_job_claim(review, mode)
    on.exit(validation_job_release(claim), add = TRUE)
  }
  checked <- validation_job_plan(review)
  plan <- checked$plan
  if (mode %in% c("check", "run") && file.exists(plan$output_dir)) {
    stop("The workflow already exists. Inspect it and use explicit resume for the same task.",
         call. = FALSE)
  }
  if (mode == "resume") validation_job_resume_check(plan)
  print(data.frame(scenario = c("H0", "H1"), R = 4000L, B = 1000L, B_boot = 1000L),
        row.names = FALSE)
  cat("PASS: frozen winner, plan, sources/runtime and 88000 independent component states.\n")
  cat("Validation ID:", plan$validation_id, "| seed:", plan$master_seed, "\n")
  cat("Workflow:", plan$output_dir, "\n")
  if (mode == "check") {
    cat("PASS: submission check completed; validation trial executions in this command: 0.\n")
    return(invisible(checked))
  }
  launcher <- file.path(review, "launcher")
  logs <- file.path(launcher, "logs")
  if (!dir.exists(logs)) stop("Missing configured log directory.", call. = FALSE)
  launcher_files <- file.path(launcher, c("validation_job.R", "configure.R",
    "submit_validation.sbatch", "launch_configuration.json", "SHA256SUMS"))
  job_record <- list(mode = mode, job_id = Sys.getenv("SLURM_JOB_ID"),
    host = Sys.info()[["nodename"]], pid = Sys.getpid(), validation_id = plan$validation_id,
    frozen_design_id = plan$frozen_design_id,
    validation_plan_signature = plan$validation_plan_signature,
    validation_plan_md5 = checked$config$plan_md5,
    launcher_files = checked$ns$trial_batch_source_fingerprints(launcher_files),
    started_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  job_file <- paste0("execution-", Sys.getenv("SLURM_JOB_ID"), "-", Sys.getpid(), "-",
    format(Sys.time(), "%Y%m%dT%H%M%S", tz = "UTC"), ".rds")
  checked$ns$.batch4_rds(job_record, file.path(logs, job_file))
  started <- Sys.time()
  progress <- function(records, task) {
    completed <- records$status == "completed"
    count <- sum(completed)
    if (count == 1L || count %% 10L == 0L || count == nrow(records)) {
      elapsed <- as.numeric(difftime(Sys.time(), started, units = "secs"))
      cat(sprintf("H0 %d/4000 | H1 %d/4000 | completed %d/8000 | elapsed %.1f sec\n",
        sum(completed & records$scenario_id == "H0"),
        sum(completed & records$scenario_id == "H1"), count, elapsed))
      flush.console()
    }
  }
  result <- checked$engine$run_independent_validation(
    calibration_selection = plan$calibration_evidence$selection,
    frozen_bundle = plan$frozen_bundle,
    calibration_evidence = plan$calibration_evidence,
    output_dir = plan$output_dir, validation_plan = plan,
    resume = identical(mode, "resume"), progress = progress)
  if (!is.list(result$classification) ||
      !isTRUE(result$classification$execution_complete) ||
      !identical(result$classification$completed_trials, 8000L) ||
      !identical(result$classification$formal_trial_executions, 8000L)) {
    stop("Validation returned without completing the frozen 8000-trial task.", call. = FALSE)
  }
  cat("Independent validation classification:", result$classification$classification, "\n")
  invisible(result)
}

if (sys.nframe() == 0L) validation_job_main()
