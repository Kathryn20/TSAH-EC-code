# External deployment contracts only. All successful dispatches below are
# synthetic in-memory stubs; real package checks inspect saved audit records.
# No patients, predictions, bootstrap draws or formal trials are generated.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || file.exists(args[[1L]])) stop("Supply a NEW test output directory.")
dir.create(args[[1L]], recursive = TRUE)
output <- normalizePath(args[[1L]])
root <- normalizePath(".")
library <- normalizePath("results/package_smoke/20261103_local01/library")
.libPaths(c(library, file.path(root, ".prototype-lib"), .libPaths()))
stopifnot(requireNamespace("tsahec", quietly = TRUE), requireNamespace("jsonlite", quietly = TRUE))
script_dir <- file.path(root, "scripts/server_calibration")
code <- new.env(parent = globalenv())
sys.source(file.path(script_dir, "calibration.R"), code)
sys.source(file.path(script_dir, "build_rng_registry.R"), code)
checks <- 0L
check <- function(value, name) {
  checks <<- checks + 1L
  if (!isTRUE(value)) stop("Deployment test failed: ", name)
  cat("PASS", name, "\n")
}
rejects <- function(expr, name) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  check(inherits(error, "error"), name)
}
archive <- file.path(root, "results/package_smoke/20261103_local01/dist/tsahec_0.1.0.tar.gz")
canonical <- list.files(file.path(root, "R"), recursive = TRUE, full.names = TRUE)
preserve <- tools::md5sum(c(archive, canonical))

# Trace numerical generators to catch accidental patient/prediction/bootstrap work.
traced <- character()
for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta")) {
  suppressMessages(trace(name, tracer = quote(stop("Deployment tests forbid random draws.")),
                         print = FALSE, where = asNamespace("stats")))
  traced <- c(traced, name)
}
suppressMessages(trace("sample.int", tracer = quote(stop("Deployment tests forbid sampling.")),
                       print = FALSE, where = baseenv()))

package <- code$server_package()
check(package$provenance$version == "0.1.0", "uses accepted installed package")
cp <- code$server_kernel("cp_program_bounds")
check(cp(80L, 0L, 2000L)$U <= .05 && cp(81L, 0L, 2000L)$U > .05,
      "unchanged package CP null cutoffs at R2000")
check(cp(1636L, 0L, 2000L)$L >= .80 && cp(1635L, 0L, 2000L)$L < .80,
      "unchanged package CP alternative cutoffs at R2000")
check(identical(cp(80L, 1L, 2000L)$U, cp(81L, 0L, 2000L)$U),
      "unknown requested outcomes enter conservative upper bound")
cfg <- code$server_search_config()
check(length(cfg$eta_grid) * length(cfg$theta_U_grid) == 60L &&
      identical(cfg$candidates, 140:200), "full manuscript grid and M range retained")
rejects(code$server_config(file.path(script_dir, "config.example.json")), "template requires explicit seed")
for (search in list(list(mode = "calibration_handoff_debug", test_only = TRUE, unit_test = FALSE),
                    list(mode = "formal_calibration", test_only = FALSE, unit_test = TRUE),
                    list(mode = "formal_calibration", test_only = TRUE, unit_test = FALSE))) {
  rejects(code$server_assert_formal(search), "formal entry rejects debug/unit qualification")
}

# New registry copies old schedules unchanged and exports saved engineering states.
source_dir <- file.path(output, "registry_input")
dir.create(source_dir)
saved_schedule <- file.path(root, "results/section42_server_smoke/20261104_local_wH0Stn/batch/rng_schedule.csv")
file.copy(saved_schedule, file.path(source_dir, "rng_schedule.csv"))
schedule <- utils::read.csv(saved_schedule, stringsAsFactors = FALSE)
saveRDS(list(rng_schedule = schedule, engineering_seed = 2026110402L),
        file.path(source_dir, "probe_context.rds"))
json_streams <- file.path(root, "results/complete_trial_debug/seed_20261026/rng_streams.json")
csv_streams <- file.path(root, "results/matching_stage2_debug/20261103_pair01/rng_streams.csv")
file.copy(json_streams, file.path(source_dir, "rng_streams.json"))
file.copy(csv_streams, file.path(source_dir, "rng_streams.csv"))
registry <- file.path(output, "prior_rng")
registry_manifest <- code$build_server_rng_registry(registry, source_dir)
check(nrow(registry_manifest) == 4L &&
      sum(registry_manifest$recorded_states) == 2L * nrow(schedule) +
        nrow(utils::read.csv(csv_streams)) + length(jsonlite::read_json(json_streams)),
      "registry preserves schedules, component CSV/JSON and engineering states")
check(all(file.exists(file.path(registry, registry_manifest$registry_path))), "registry exports durable schedule files")
old_registry <- options(tsahec.rng_registry_root = registry)
registry_check <- code$server_registry(registry)
check(length(registry_check$paths) == 4L, "portable registry provenance validates")
changed_path <- registry_check$paths[[1L]]
original_registry_bytes <- readBin(changed_path, "raw", n = file.info(changed_path)$size)
writeBin(c(original_registry_bytes, charToRaw("\n")), changed_path)
rejects(code$server_registry(registry), "registry source drift rejected")
writeBin(original_registry_bytes, changed_path)
options(old_registry)
rejects(code$build_server_rng_registry(registry, source_dir), "registry refuses overwrite")

valid <- jsonlite::read_json(file.path(script_dir, "config.example.json"), simplifyVector = TRUE)
valid$master_seed <- 123456L
valid$output_dir <- file.path(output, "future_formal_plan")
valid$prior_rng_dir <- registry
config_file <- file.path(output, "config.json")
jsonlite::write_json(valid, config_file, auto_unbox = TRUE, null = "null")
config <- code$server_config(config_file)
check(config$master_seed == 123456L && config$workers == 2L, "explicit deployment configuration accepted")
invalid <- valid; invalid$workers <- 0L
jsonlite::write_json(invalid, config_file, auto_unbox = TRUE, null = "null")
rejects(code$server_config(config_file), "invalid worker count rejected")

# Submission scripts are parsed, never submitted to a scheduler.
dir.create(config$output_dir)
jobs <- code$server_slurm(config, script_dir, file.path(R.home("bin"), "Rscript"),
                         library, c("candidate-a", "candidate-b", "candidate-c"))
check(all(vapply(jobs, function(p) system2("bash", c("-n", shQuote(p))) == 0L, logical(1))),
      "generated Slurm scripts parse")
check(any(grepl("--array=1-3%2", readLines(jobs[[1L]]), fixed = TRUE)), "array concurrency is frozen")
check(!any(grepl("validation", unlist(lapply(jobs, readLines)))), "generated jobs stop at calibration")
empty <- config; empty$output_dir <- file.path(output, "empty_plan"); dir.create(empty$output_dir)
empty_jobs <- code$server_slurm(empty, script_dir, file.path(R.home("bin"), "Rscript"), library, character())
check(length(empty_jobs) == 1L && basename(empty_jobs) == "collect.sbatch", "empty shortlist produces no candidate array")

# Exercise manifest/source guards with synthetic metadata. Only the mathematical
# search validator is stubbed in this isolated test environment. The public
# loader with the real validator must reject the same synthetic search.
view <- new.env(parent = globalenv())
sys.source(file.path(script_dir, "calibration.R"), view)
view$server_assert_formal <- function(search) invisible(TRUE)
unit_plan <- file.path(output, "manifest_fixture")
unit_code <- file.path(output, "code_fixture")
dir.create(unit_plan); dir.create(unit_code)
file.copy(code$server_files(script_dir), unit_code)
fake_search <- list(mode = "formal_calibration", test_only = FALSE, unit_test = FALSE,
                    search_signature = "synthetic-search", batches = list(`candidate-a` = list()))
search_path <- file.path(unit_plan, "search_spec.rds")
saveRDS(fake_search, search_path)
deployment <- list(schema = "tsahec_external_calibration_plan_v1", mode = "formal_calibration",
  budget = list(R = 2000L, B = 1000L, B_boot = 1000L),
  config = list(output_dir = unit_plan, prior_rng_dir = registry), package = package,
  external_sources = code$server_fingerprint(code$server_files(unit_code)),
  artifacts = code$server_fingerprint(search_path),
  registry = registry_check$fingerprints, candidate_ids = "candidate-a",
  search_signature = "synthetic-search")
write_plan <- function(value) {
  value$signature <- code$server_kernel(".simulation_signature")(value[setdiff(names(value), "signature")])
  saveRDS(value, file.path(unit_plan, "deployment_manifest.rds"))
}
write_plan(deployment)
check(is.list(view$server_read_plan(unit_plan, unit_code)), "manifest loading with explicit unit search stub")
rejects(code$server_read_plan(unit_plan, unit_code), "real public validator rejects synthetic formal assertion")
copy_path <- code$server_files(unit_code)[[1L]]
copy_bytes <- readBin(copy_path, "raw", n = file.info(copy_path)$size)
writeBin(c(copy_bytes, charToRaw("\n")), copy_path)
rejects(view$server_read_plan(unit_plan, unit_code), "external source change rejected")
writeBin(copy_bytes, copy_path)
bad <- deployment; bad$package$runtime$R_version <- "changed"; write_plan(bad)
rejects(view$server_read_plan(unit_plan, unit_code), "runtime drift rejected")
bad <- deployment; bad$candidate_ids <- "wrong-candidate"; write_plan(bad)
rejects(view$server_read_plan(unit_plan, unit_code), "candidate identity drift rejected")
bad <- deployment; bad$budget$B_boot <- 50L; write_plan(bad)
rejects(view$server_read_plan(unit_plan, unit_code), "changed numeric budget rejected even with recomputed manifest signature")
write_plan(deployment)
changed_search <- fake_search; changed_search$budget <- 1L; saveRDS(changed_search, search_path)
rejects(view$server_read_plan(unit_plan, unit_code), "changed search or budget artifact rejected")
saveRDS(fake_search, search_path)
check(is.list(view$server_read_plan(unit_plan, unit_code)), "restored unit manifest is readable")

# Recheck real compact records against the original package contracts.
reference <- file.path(root, "results/section42_server_smoke/20261104_local_wH0Stn/batch")
batch <- readRDS(file.path(reference, "batch_spec.rds"))
fixture_root <- file.path(output, "record_fixture")
folder <- file.path(fixture_root, "candidates", "candidate-a")
dir.create(file.path(folder, "trials"), recursive = TRUE)
file.copy(file.path(reference, c("batch_spec.rds", "checkpoint.rds")), folder)
trial_paths <- list.files(file.path(reference, "trials"), full.names = TRUE)
file.copy(trial_paths, file.path(folder, "trials"))
search <- list(batches = list(`candidate-a` = batch))
check(code$server_check_records(search, fixture_root), "real saved compact records pass durable-file checks")
check(!code$server_check_records(list(batches = list(missing = batch)), fixture_root),
      "missing candidate remains incomplete")
checkpoint_path <- file.path(folder, "checkpoint.rds")
manifest <- readRDS(checkpoint_path)
changed <- manifest; changed$records$phi_pos[[1L]] <- 1 - changed$records$phi_pos[[1L]]
saveRDS(changed, checkpoint_path)
rejects(code$server_check_records(search, fixture_root), "modified record rejected against compact checkpoint")
changed <- manifest; changed$records$status[[1L]] <- "unknown"
saveRDS(changed, checkpoint_path)
rejects(code$server_check_records(search, fixture_root), "unknown task state rejected")
changed <- manifest; changed$records$status[[1L]] <- "failed"
saveRDS(changed, checkpoint_path)
check(!code$server_check_records(search, fixture_root), "failed task remains incomplete")
saveRDS(manifest, checkpoint_path)
changed <- manifest; changed$records <- changed$records[-1L, ]
saveRDS(changed, checkpoint_path)
rejects(code$server_check_records(search, fixture_root), "missing requested record rejected")
changed <- manifest; changed$records$task_id[[2L]] <- changed$records$task_id[[1L]]
saveRDS(changed, checkpoint_path)
rejects(code$server_check_records(search, fixture_root), "duplicate requested record rejected")
saveRDS(manifest, checkpoint_path)
first <- file.path(folder, "trials", basename(trial_paths[[1L]]))
bytes <- readBin(first, "raw", n = file.info(first)$size)
writeBin(c(bytes, as.raw(0L)), first)
rejects(code$server_check_records(search, fixture_root), "changed trial file hash rejected")
writeBin(bytes, first)
check(code$server_check_records(search, fixture_root), "restored test copy validates")
changed_trial <- readRDS(first)
changed_trial$run_spec$B_boot <- 50L
saveRDS(changed_trial, first)
changed <- manifest
changed$checkpoint_hashes[[changed_trial$task_id]] <- unname(tools::md5sum(first))
saveRDS(changed, checkpoint_path)
rejects(code$server_check_records(search, fixture_root), "trial budget drift rejected beyond file-hash consistency")
writeBin(bytes, first); saveRDS(manifest, checkpoint_path)

# Worker and collection dispatcher contracts use isolated stubs. These objects
# are unit fixtures and cannot pass the real public search validator.
mock <- new.env(parent = globalenv())
sys.source(file.path(script_dir, "calibration.R"), mock)
mock_root <- file.path(output, "dispatcher_fixture")
dir.create(file.path(mock_root, "locks"), recursive = TRUE)
dir.create(file.path(mock_root, "logs"))
dir.create(file.path(mock_root, "candidates"))
fake <- list(root = mock_root, manifest = list(candidate_ids = "candidate-a"),
             search = list(batches = list(`candidate-a` = list(unit_test = TRUE)), search_signature = "unit-only"))
mock$server_read_plan <- function(...) fake
dispatches <- 0L; fail <- FALSE; complete <- TRUE; produced <- NULL
real_kernel <- mock$server_kernel
mock$server_kernel <- function(name) {
  if (name == "run_trial_batch") return(function(batch, output_dir, resume, progress) {
    dispatches <<- dispatches + 1L
    if (fail) stop("intentional unit worker failure")
    list(records = data.frame(status = "completed"))
  })
  if (name == ".calibration_handoff_write") return(function(search, path, completed) {
    produced <<- completed
    list(adapter = list(frozen_design = NULL, status = if (completed) "no-rule" else "incomplete"),
         evidence = list(status = if (completed) "no_admissible_design" else "incomplete_execution"))
  })
  real_kernel(name)
}
mock$server_check_records <- function(...) complete
old_job <- Sys.getenv("SLURM_JOB_ID", unset = NA_character_)
old_slot <- Sys.getenv("SLURM_ARRAY_TASK_ID", unset = NA_character_)
old_threads <- Sys.getenv(c("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"), unset = NA_character_)
Sys.setenv(SLURM_JOB_ID = "999999")
Sys.setenv(OMP_NUM_THREADS = "1", OPENBLAS_NUM_THREADS = "1", MKL_NUM_THREADS = "1")
Sys.unsetenv("SLURM_ARRAY_TASK_ID")
mock$server_worker(mock_root, 1L, script_dir)
check(dispatches == 1L && !dir.exists(file.path(mock_root, "locks/candidate-a.lock")),
      "worker dispatches once and releases its lock")
fail <- TRUE
rejects(mock$server_worker(mock_root, 1L, script_dir), "worker errors propagate")
check(!dir.exists(file.path(mock_root, "locks/candidate-a.lock")), "failed worker releases its lock")
rejects(mock$server_worker(mock_root, 2L, script_dir), "unknown candidate slot rejected")
lock <- mock$server_lock(mock_root, "candidate-a")
rejects(mock$server_worker(mock_root, 1L, script_dir), "concurrent writer rejected")
rejects(mock$server_collect(mock_root, script_dir), "collection refuses an active candidate lock")
unlink(lock, recursive = TRUE)
complete <- FALSE
mock$server_collect(mock_root, script_dir)
check(identical(produced, FALSE), "collector marks partial execution incomplete")
complete <- TRUE
mock$server_collect(mock_root, script_dir)
check(identical(produced, TRUE) && !file.exists(file.path(mock_root, "frozen_design.rds")),
      "complete no-winner result remains without a frozen winner")

lock <- mock$server_lock(mock_root, "candidate-a")
queue <- "999999 active"
mock$system2 <- function(...) queue
rejects(mock$server_unlock(mock_root, "candidate-a", script_dir), "active scheduler owner cannot be unlocked")
queue <- structure("scheduler error", status = 1L)
rejects(mock$server_unlock(mock_root, "candidate-a", script_dir), "scheduler uncertainty cannot clear a lock")
queue <- character()
mock$server_unlock(mock_root, "candidate-a", script_dir)
check(!dir.exists(lock), "explicit recovery clears only an ended owner's lock")

# Mock sbatch in a private PATH. These calls create no Slurm jobs.
fake_bin <- file.path(output, "bin"); dir.create(fake_bin)
fake_rscript <- file.path(fake_bin, "Rscript")
writeLines(c("#!/bin/bash", "# Synthetic status check only. No R code executes.", "exit 0"), fake_rscript)
Sys.chmod(fake_rscript, "0755")
counter <- file.path(output, "sbatch_counter")
capture <- file.path(output, "sbatch_arguments")
sbatch <- file.path(fake_bin, "sbatch")
writeLines(c("#!/bin/bash", "set -eu", "n=0", 'if [[ -f "$TEST_COUNTER" ]]; then read -r n < "$TEST_COUNTER"; fi',
  'n=$((n + 1))', 'printf "%s\\n" "$n" > "$TEST_COUNTER"',
  'printf "%s\\n" "$*" >> "$TEST_CAPTURE"', 'printf "%s\\n" "$((90000 + n))"'), sbatch)
Sys.chmod(sbatch, "0755")
saveRDS(list(unit_test = TRUE), file.path(config$output_dir, "deployment_manifest.rds"))
submit <- function(path) suppressWarnings(system2("bash",
  c(shQuote(file.path(script_dir, "submit_calibration.sh")), shQuote(path)),
  env = c(paste0("PATH=", shQuote(paste(fake_bin, Sys.getenv("PATH"), sep = .Platform$path.sep))),
          paste0("TEST_COUNTER=", shQuote(counter)), paste0("TEST_CAPTURE=", shQuote(capture))),
  stdout = TRUE, stderr = TRUE))
submitted <- submit(config$output_dir)
check(is.null(attr(submitted, "status")) && readLines(counter) == "2", "synthetic scheduler submits array and collector")
check(any(grepl("--dependency=afterany:90001", readLines(capture), fixed = TRUE)),
      "collection waits for every array task, including failures")
again <- submit(config$output_dir)
check(!is.null(attr(again, "status")) && readLines(counter) == "2", "duplicate submission rejected")
if (is.na(old_job)) Sys.unsetenv("SLURM_JOB_ID") else Sys.setenv(SLURM_JOB_ID = old_job)
if (is.na(old_slot)) Sys.unsetenv("SLURM_ARRAY_TASK_ID") else Sys.setenv(SLURM_ARRAY_TASK_ID = old_slot)
for (name in names(old_threads)) {
  if (is.na(old_threads[[name]])) Sys.unsetenv(name) else do.call(Sys.setenv, setNames(list(old_threads[[name]]), name))
}

for (name in traced) suppressMessages(untrace(name, where = asNamespace("stats")))
suppressMessages(untrace("sample.int", where = baseenv()))
check(identical(preserve, tools::md5sum(c(archive, canonical))), "original package archive and every R module unchanged")
jsonlite::write_json(list(checks = checks, new_trials = 0L, bootstrap_draws = 0L,
  formal_calibration_trials = 0L, formal_validation_trials = 0L,
  synthetic_dispatches = dispatches, evidence_scope = "unit_contracts_and_saved_audit_readback"),
  file.path(output, "test_summary.json"), auto_unbox = TRUE, pretty = TRUE)
cat("PASS:", checks, "deployment checks; zero new simulation trials.\n")
