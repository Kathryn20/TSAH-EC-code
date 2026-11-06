# Deterministic entry-controller tests: mock records only, no DGP/planning/bootstrap.
entry <- normalizePath("user/simulation_aim1.R", mustWork = TRUE)
helper <- normalizePath("R/simulation/aim1_user_runtime.R", mustWork = TRUE)
stopifnot(length(readLines(entry)) < 50L,
  !file.exists("R/workflows/aim1_user_runtime.R"))
old_wd <- getwd()
scratch <- tempfile("aim1-user-test-", tmpdir = tempdir())
dir.create(scratch)
scratch <- normalizePath(scratch)
env <- new.env(parent = .GlobalEnv)
seed_before <- if (exists(".Random.seed", .GlobalEnv)) get(".Random.seed", .GlobalEnv) else NULL
setwd(scratch)
source(entry, local = env)
entry_env <- new.env(parent = .GlobalEnv)
sys.source(entry, envir = entry_env)
stopifnot(identical(entry_env$.aim1_user_root, env$.aim1_user_root),
  identical(env$.aim1_user_files(), file.path(env$.aim1_user_root,
    c("user/simulation_aim1.R", "R/simulation/aim1_user_runtime.R"))))
stopifnot(identical(getwd(), scratch), !exists("prepare_aim1_plan", env, inherits = FALSE),
  identical(seed_before, if (exists(".Random.seed", .GlobalEnv)) get(".Random.seed", .GlobalEnv) else NULL))
env$.aim1_user_load <- function() invisible(NULL)
env$.aim1_write_rds <- function(value, path) saveRDS(value, path, version = 3L)
env$expected_source <- list(fingerprint = "unchanged_mock_engine")
env$prepare_aim1_plan <- function(spec) {
  spec$output_dir <- file.path(normalizePath(dirname(spec$output_dir)), basename(spec$output_dir))
  tasks <- data.frame(replicate_id = seq_len(spec$R), scenario_id = "H1", setting_id = "stable",
    task_id = paste0("stable__H1__", seq_len(spec$R)), packet_id = paste0("packet-", seq_len(spec$R)))
  list(spec = spec, tasks = tasks, plan_id = "deterministic-mock-plan",
    streams = setNames(lapply(tasks$task_id, function(id) list(mock_state = id)), tasks$task_id),
    rng_schedule = data.frame(rng_state = paste0("mock-state-", seq_len(spec$R))),
    source = env$expected_source, runtime = list(R = "mock_runtime"))
}
env$validate_aim1_plan <- function(plan) {
  if (!identical(plan$source, env$expected_source)) stop("mock source drift")
  invisible(TRUE)
}
env$calls <- 0L
env$fail_at <- NA_integer_
env$run_aim1_replicate <- function(plan, setting_id, scenario_id, replicate_id) {
  env$calls <- env$calls + 1L
  task <- plan$tasks[plan$tasks$replicate_id == replicate_id, , drop = FALSE]
  root <- file.path(plan$spec$output_dir, task$task_id)
  dir.create(root)
  if (identical(replicate_id, env$fail_at)) stop("injected software error")
  rows <- data.frame(method = plan$spec$methods, plan_id = plan$plan_id,
    task_id = task$task_id, packet_id = task$packet_id, ate = seq_len(4L) / 10)
  value <- list(schema = "tsah_aim1_replicate_v1", run_status = "completed", plan_id = plan$plan_id,
    task = task, source = plan$source, runtime = plan$runtime, test_only = TRUE,
    shared_packet = list(streams = plan$streams[[task$task_id]]),
    method_status = data.frame(method = plan$spec$methods, status = "completed"), method_records = rows)
  saveRDS(plan, file.path(root, "plan.rds"))
  saveRDS(value, file.path(root, "replicate.rds"))
  files <- list.files(root, full.names = TRUE)
  utils::write.csv(data.frame(file = basename(files), bytes = file.info(files)$size,
    md5 = unname(tools::md5sum(files))), file.path(root, "artifact_manifest.csv"), row.names = FALSE)
  invisible(value)
}
expect_error <- function(expr, pattern) {
  value <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(value, "error"), grepl(pattern, conditionMessage(value), fixed = TRUE))
}
writeLines("rng_state\nmock-prior", "prior.csv")
cfg <- env$aim1_config("run01", 123L, strrep("a", 40L), R = 2L,
  prior_rng_schedule_files = "prior.csv")
stopifnot(cfg$n_S == 68L, cfg$M_source == "supplied_debug", cfg$R == 2L,
  identical(cfg$settings$stable, list(lambda = .5, baseline_profile = "stable")))
plan_dir <- env$prepare_aim1_user(cfg)
saved_plan <- readRDS(file.path(plan_dir, "user_plan.rds"))
stopifnot(identical(plan_dir, file.path(scratch, "run01")),
  identical(saved_plan$spec$prior_rng_schedule_files, file.path(scratch, "prior.csv")))
stopifnot(env$calls == 0L, file.exists(file.path(plan_dir, "user_plan.rds")),
  all(utils::read.csv(file.path(plan_dir, "task_status.csv"))$status == "not_started"))
expect_error(env$prepare_aim1_user(cfg), "Use a new output_dir")
result <- env$run_aim1_user("run01")
stopifnot(env$calls == 2L, nrow(result$method_records) == 8L,
  all(result$task_status$status == "completed"), identical(getwd(), scratch))
expect_error(env$run_aim1_user(plan_dir), "resume = TRUE")
again <- env$run_aim1_user("run01", resume = TRUE)
stopifnot(env$calls == 2L, identical(result$method_records, again$method_records))
case <- file.path(plan_dir, result$task_status$task_id[[1L]], "replicate.rds")
bytes <- readBin(case, "raw", n = file.info(case)$size)
cat("tamper", file = case, append = TRUE)
expect_error(env$run_aim1_user(plan_dir, resume = TRUE), "audit hash mismatch")
writeBin(bytes, case)
env$expected_source <- list(fingerprint = "changed")
expect_error(env$run_aim1_user(plan_dir, resume = TRUE), "mock source drift")
env$expected_source <- list(fingerprint = "unchanged_mock_engine")
context_path <- file.path(plan_dir, "user_context.rds")
context <- readRDS(context_path)
changed <- context; changed$entry_md5[[1L]] <- "changed"
saveRDS(changed, context_path)
expect_error(env$run_aim1_user(plan_dir, resume = TRUE), "entry source changed")
saveRDS(context, context_path)
plan_path <- file.path(plan_dir, "user_plan.rds")
plan <- readRDS(plan_path); changed <- plan; changed$spec$B <- 200L
saveRDS(changed, plan_path)
expect_error(env$run_aim1_user(plan_dir, resume = TRUE), "plan or entry source changed")
saveRDS(plan, plan_path, version = 3L)
cfg$output_dir <- file.path(scratch, "run02")
failure_dir <- env$prepare_aim1_user(cfg)
env$fail_at <- 2L
expect_error(env$run_aim1_user(failure_dir), "injected software error")
status <- utils::read.csv(file.path(failure_dir, "task_status.csv"))
snapshot <- readRDS(file.path(failure_dir, "user_failure.rds"))
stopifnot(identical(status$status, c("completed", "execution_error")),
  identical(snapshot$statistical_decision_assigned, FALSE), identical(getwd(), scratch))
calls <- env$calls
expect_error(env$run_aim1_user(failure_dir, resume = TRUE), "failed-task retry is not supported")
stopifnot(env$calls == calls)
cfg$output_dir <- file.path(scratch, "run03")
partial_dir <- env$prepare_aim1_user(cfg)
partial_plan <- readRDS(file.path(partial_dir, "user_plan.rds"))
env$fail_at <- NA_integer_
env$run_aim1_replicate(partial_plan, "stable", "H1", 1L)
calls <- env$calls
completed <- env$run_aim1_user(partial_dir, resume = TRUE)
stopifnot(env$calls == calls + 1L, all(completed$task_status$status == "completed"))
cfg$output_dir <- file.path(scratch, "run04")
incomplete_dir <- env$prepare_aim1_user(cfg)
incomplete_plan <- readRDS(file.path(incomplete_dir, "user_plan.rds"))
dir.create(file.path(incomplete_dir, incomplete_plan$tasks$task_id[[1L]]))
calls <- env$calls
expect_error(env$run_aim1_user(incomplete_dir, resume = TRUE), "Incomplete task")
stopifnot(env$calls == calls)
stopifnot(identical(seed_before,
  if (exists(".Random.seed", .GlobalEnv)) get(".Random.seed", .GlobalEnv) else NULL))
setwd(old_wd)
unlink(scratch, recursive = TRUE)
cat("PASS: Aim 1 user entry, identities, audit hashes, completed-task resume and stop-on-error (mock records only).\n")
