# Small user controller; the design/DGP/analysis remain in the existing engine.
# Purpose/input/output: explicit config -> frozen debug plan -> audited method rows.
.aim1_user_at_root <- function(code) {
  previous <- getwd(); on.exit(setwd(previous), add = TRUE)
  setwd(.aim1_user_root)
  force(code)
}
.aim1_user_load <- function() source("R/load_aim1.R", local = FALSE)
.aim1_user_path <- function(path, must_work = FALSE) {
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) stop("Supply one nonempty path.")
  path <- path.expand(path)
  if (!grepl("^(/|[A-Za-z]:[/\\\\])", path)) path <- file.path(getwd(), path)
  if (must_work) normalizePath(path, mustWork = TRUE) else path
}
.aim1_user_files <- function() file.path(.aim1_user_root,
  c("user/simulation_aim1.R", "R/simulation/aim1_user_runtime.R"))
.aim1_user_hashes <- function() unname(tools::md5sum(.aim1_user_files()))
.aim1_user_csv <- function(value, path) {
  tmp <- tempfile("aim1-user-", tmpdir = dirname(path))
  on.exit(unlink(tmp), add = TRUE)
  utils::write.csv(value, tmp, row.names = FALSE)
  if (!file.rename(tmp, path)) stop("Cannot save Aim 1 user task status.")
}

# The current engine supports stable baselines and supplied_debug M only.
# Seed, output and source version are deliberate required inputs, never guessed.
aim1_config <- function(output_dir, master_seed, manuscript_commit,
                        x = 41L, M = 140L, n_H = 230L, R = 1L,
                        scenario_ids = "H1", lambda = .50,
                        B = 100L, B_boot = 100L,
                        prior_rng_schedule_files = character()) {
  list(n_S = 68L, x = x, M = M, n_H = n_H,
    scenario_ids = scenario_ids,
    settings = list(stable = list(lambda = lambda, baseline_profile = "stable")),
    methods = c("support", "matching", "planning_only", "rct_only"),
    R = R, B = B, B_boot = B_boot, master_seed = master_seed,
    manuscript_commit = manuscript_commit, output_dir = path.expand(output_dir),
    M_source = "supplied_debug", kappa = .50, rho_min = .10, xi = .50,
    alpha_star = .05, p0 = .45, p1 = .60,
    prior_rng_schedule_files = prior_rng_schedule_files,
    plan_name = "aim1_user_debug")
}

# Preparation allocates named RNG states, but generates no patients or draws.
# An existing directory is rejected; change neither the seed nor plan to resume.
prepare_aim1_user <- function(config) {
  if (!is.list(config)) stop("Supply a configuration from aim1_config().")
  config$output_dir <- .aim1_user_path(config$output_dir)
  if (length(config$prior_rng_schedule_files)) {
    config$prior_rng_schedule_files <- vapply(config$prior_rng_schedule_files,
      .aim1_user_path, character(1), must_work = TRUE, USE.NAMES = FALSE)
  }
  .aim1_user_at_root({
  .aim1_user_load()
  plan <- prepare_aim1_plan(config)
  root <- plan$spec$output_dir
  if (file.exists(root)) stop("Use a new output_dir, or resume the saved plan.")
  if (!dir.create(root, recursive = TRUE)) stop("Cannot create Aim 1 output directory.")
  .aim1_write_rds(plan, file.path(root, "user_plan.rds"))
  .aim1_user_csv(plan$rng_schedule, file.path(root, "rng_schedule.csv"))
  .aim1_write_rds(list(schema = "tsah_aim1_user_v1", plan_id = plan$plan_id,
    plan_md5 = unname(tools::md5sum(file.path(root, "user_plan.rds"))),
    rng_schedule_md5 = unname(tools::md5sum(file.path(root, "rng_schedule.csv"))),
    entry_md5 = .aim1_user_hashes(), test_only = TRUE,
    qualification = "supplied_debug; not_calibrated; validation_not_performed"),
    file.path(root, "user_context.rds"))
  status <- plan$tasks
  status$status <- "not_started"; status$error <- NA_character_
  .aim1_user_csv(status, file.path(root, "task_status.csv"))
  message("Prepared ", nrow(status), " fixed-input packets / ", 4L * nrow(status),
    " method executions. Prior RNG checks cover only the supplied schedule files.")
  root
  })
}

# Verify a completed task before using it, including every recorded audit file.
# A partial/failed directory is preserved and stops; it is never silently rerun.
.aim1_user_completed <- function(root, plan, task) {
  manifest_path <- file.path(root, "artifact_manifest.csv")
  if (!file.exists(manifest_path)) stop("Incomplete task; preserved at ", root)
  manifest <- utils::read.csv(manifest_path, stringsAsFactors = FALSE)
  files <- list.files(root, recursive = TRUE, full.names = FALSE)
  files <- sort(setdiff(files, "artifact_manifest.csv"))
  if (!all(c("file", "bytes", "md5") %in% names(manifest)) ||
      anyNA(manifest) || anyDuplicated(manifest$file) ||
      !identical(sort(manifest$file), files)) stop("Aim 1 task manifest is incomplete or changed.")
  paths <- file.path(root, manifest$file)
  if (!identical(as.numeric(manifest$bytes), as.numeric(file.info(paths)$size)) ||
      !identical(manifest$md5, unname(tools::md5sum(paths)))) stop("Aim 1 audit hash mismatch.")
  value <- readRDS(file.path(root, "replicate.rds"))
  if (!identical(value$schema, "tsah_aim1_replicate_v1") ||
      !identical(value$run_status, "completed") || !identical(value$plan_id, plan$plan_id) ||
      !identical(value$task$task_id, task$task_id) ||
      !identical(value$source, plan$source) || !identical(value$runtime, plan$runtime) ||
      !identical(value$test_only, TRUE) ||
      !identical(readRDS(file.path(root, "plan.rds")), plan) ||
      !identical(value$shared_packet$streams, plan$streams[[task$task_id]]) ||
      !identical(value$method_status$method, plan$spec$methods) ||
      !all(value$method_status$status == "completed")) stop("Completed Aim 1 task identity mismatch.")
  rows <- value$method_records
  if (!is.data.frame(rows) || nrow(rows) != 4L ||
      !all(c("method", "plan_id", "task_id", "packet_id") %in% names(rows)) ||
      !identical(as.character(rows$method), plan$spec$methods) ||
      !all(rows$plan_id == plan$plan_id) || !all(rows$task_id == task$task_id) ||
      !all(rows$packet_id == task$packet_id)) stop("Aim 1 method records do not match the task.")
  rows
}

# Run the declared small batch. Stop on software/data errors with task status;
# errors are never converted to phi2=0. Completed-task resume only, no retry.
# Use one controller per plan directory; this is not a parallel/formal runner.
run_aim1_user <- function(plan_dir, resume = FALSE) {
  plan_dir <- .aim1_user_path(plan_dir, must_work = TRUE)
  .aim1_user_at_root({
  if (!is.logical(resume) || length(resume) != 1L || is.na(resume)) stop("resume must be TRUE/FALSE.")
  .aim1_user_load()
  root <- normalizePath(path.expand(plan_dir), mustWork = TRUE)
  context <- readRDS(file.path(root, "user_context.rds"))
  plan_path <- file.path(root, "user_plan.rds")
  if (!identical(context$schema, "tsah_aim1_user_v1") || !identical(context$test_only, TRUE) ||
      !identical(context$plan_md5, unname(tools::md5sum(plan_path))) ||
      !identical(context$rng_schedule_md5,
        unname(tools::md5sum(file.path(root, "rng_schedule.csv")))) ||
      !identical(context$entry_md5, .aim1_user_hashes())) stop("Aim 1 user plan or entry source changed.")
  plan <- readRDS(plan_path)
  validate_aim1_plan(plan)
  if (!identical(plan$plan_id, context$plan_id) || !identical(root, plan$spec$output_dir)) {
    stop("Aim 1 plan identity/output directory mismatch; prepare separately on each machine.")
  }
  if (file.exists(file.path(root, "user_failure.rds"))) {
    stop("Failed Aim 1 user run is preserved; failed-task retry is not supported.")
  }
  tasks <- plan$tasks
  task_dirs <- file.path(root, tasks$task_id)
  if (!resume && any(file.exists(task_dirs))) stop("Existing tasks require resume = TRUE.")
  status <- tasks; status$status <- "not_started"; status$error <- NA_character_
  rows <- vector("list", nrow(tasks))
  # Verify all existing tasks before starting any missing task.
  for (i in which(file.exists(task_dirs))) {
    rows[[i]] <- .aim1_user_completed(task_dirs[[i]], plan, tasks[i, , drop = FALSE])
    status$status[[i]] <- "completed"
  }
  .aim1_user_csv(status, file.path(root, "task_status.csv"))
  for (i in which(status$status != "completed")) {
    status$status[[i]] <- "running"
    .aim1_user_csv(status, file.path(root, "task_status.csv"))
    tryCatch({
      run_aim1_replicate(plan, tasks$setting_id[[i]], tasks$scenario_id[[i]], tasks$replicate_id[[i]])
      rows[[i]] <- .aim1_user_completed(task_dirs[[i]], plan, tasks[i, , drop = FALSE])
      status$status[[i]] <- "completed"
      .aim1_user_csv(status, file.path(root, "task_status.csv"))
    }, error = function(error) {
      status$status[[i]] <- "execution_error"; status$error[[i]] <- conditionMessage(error)
      .aim1_user_csv(status, file.path(root, "task_status.csv"))
      .aim1_write_rds(list(task = tasks[i, , drop = FALSE], plan_id = plan$plan_id,
        error = conditionMessage(error), statistical_decision_assigned = FALSE),
        file.path(root, "user_failure.rds"))
      stop(error)
    })
  }
  records <- do.call(rbind, rows); rownames(records) <- NULL
  .aim1_user_csv(records, file.path(root, "method_records.csv"))
  list(plan_dir = root, task_status = status, method_records = records,
    test_only = TRUE, validation_status = "not_performed")
  })
}
