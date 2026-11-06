# Local contract checks. No Monte Carlo trials or bootstrap draws are run.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || file.exists(args[[1L]])) stop("Supply a NEW test directory.")
dir.create(args[[1L]], recursive = TRUE)
output <- normalizePath(args[[1L]])
root <- normalizePath(".")
.libPaths(c(file.path(root, "results/package_smoke/20261103_local01/library"),
             file.path(root, ".prototype-lib"), .libPaths()))
code <- new.env(parent = globalenv())
directory <- file.path(root, "scripts/server_pilot121_180")
sys.source(file.path(directory, "pilot.R"), code)
deps <- code$pilot_load(directory)
n <- 0L
check <- function(x, label) {
  n <<- n + 1L
  if (!isTRUE(x)) stop("Pilot test failed: ", label)
  cat("PASS", label, "\n")
}
rejects <- function(expr, label) check(inherits(tryCatch({force(expr); NULL}, error = identity), "error"), label)
kernel <- code$server_kernel
preserve <- tools::md5sum(c(deps, list.files(file.path(root, "R"), recursive = TRUE, full.names = TRUE),
  file.path(root, "results/package_smoke/20261103_local01/dist/tsahec_0.1.0.tar.gz")))
spec <- code$pilot_spec()
check(identical(spec$candidates, 121:180) && length(spec$eta_grid) * length(spec$theta_U_grid) == 36L,
      "exact 36-pair grid and M121:180")
check(identical(spec$control_prior, c(9, 11)) && identical(spec$experimental_prior, c(1, 1)) &&
      spec$n_S == 68L && spec$r_L == 28L && spec$r_U == 45L && spec$theta_L == .1,
      "requested gate and planning priors")
check(spec$grid_scope == "debug_subgrid" && spec$reference_c0 == .1 && spec$reference_c1 == .8 &&
      spec$max_shortlist == 3L, "pilot provenance and unchanged reference screen")
cp <- kernel("cp_program_bounds")
check(abs(cp(0L, 0L, 50L)$U - (1 - .025^(1/50))) < 1e-12 && cp(0L, 0L, 50L)$U > .05,
      "R50 cannot certify H0 bound even with zero positives")
check(identical(cp(0L, 1L, 50L)$U, cp(1L, 0L, 50L)$U), "unknown decisions use conservative bound")

# RNG reservations do not sample baselines, outcomes, predictions or bootstrap.
invisible(loadNamespace("parallel"))
for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta")) {
  suppressMessages(trace(name, quote(stop("No patient/numeric draws in these tests.")), print = FALSE, where = asNamespace("stats")))
}
suppressMessages(trace("sample.int", quote(stop("No resampling in these tests.")), print = FALSE, where = baseenv()))
set.seed(17L); before <- .Random.seed
rng <- code$make_calibration_debug_streams(2026110552L, 50L)
check(identical(.Random.seed, before) && nrow(rng$schedule) == 1100L && !anyDuplicated(rng$schedule$rng_state),
      "1100 pilot component states; caller RNG unchanged")
formal <- kernel("make_production_component_streams")(2026110551L, 2000L, "calibration")
check(nrow(formal$schedule) == 44000L && !any(rng$schedule$rng_state %in% formal$schedule$rng_state),
      "new seed disjoint from active formal reservation")
rejects(code$make_calibration_debug_streams(2026110552L, 50L, rng$schedule$rng_state), "duplicate prior states rejected")

registry_scope <- new.env(parent = globalenv())
sys.source(file.path(root, "scripts/server_calibration/build_rng_registry.R"), registry_scope)
input <- file.path(output, "registry_input"); dir.create(input)
write.csv(rng$schedule, file.path(input, "rng_schedule.csv"), row.names = FALSE)
registry <- file.path(output, "registry")
registry_scope$build_server_rng_registry(registry, input)
formal_cfg <- jsonlite::read_json(file.path(root, "scripts/server_calibration/config.example.json"), simplifyVector = TRUE)
formal_cfg$master_seed <- 2026110551L
formal_cfg$output_dir <- file.path(output, "formal_plan")
formal_cfg$prior_rng_dir <- registry
formal_file <- file.path(output, "formal.json")
jsonlite::write_json(formal_cfg, formal_file, auto_unbox = TRUE, null = "null")
config <- jsonlite::read_json(file.path(directory, "config.example.json"), simplifyVector = TRUE)
config$output_dir <- file.path(output, "pilot_plan")
config$prior_rng_dir <- registry
config$active_formal_config <- formal_file
config_file <- file.path(output, "pilot.json")
write_cfg <- function(x) jsonlite::write_json(x, config_file, auto_unbox = TRUE, null = "null")
write_cfg(config); config <- code$pilot_config(config_file)
check(config$workers == 2L && config$master_seed == 2026110552L, "independent pilot configuration accepted")
rejects(code$pilot_rng(config), "pilot rejects a registry containing its own prior schedule before patient generation")
bad <- config; bad$master_seed <- 2026110551L; write_cfg(bad)
rejects(code$pilot_config(config_file), "same master seed as formal job rejected")
bad <- config; bad$output_dir <- formal_cfg$output_dir; write_cfg(bad)
rejects(code$pilot_config(config_file), "formal output directory cannot be reused")
bad <- config; bad$resources$partition <- "q;bad"; write_cfg(bad)
rejects(code$pilot_config(config_file), "invalid scheduler option rejected")
write_cfg(config)
dir.create(config$output_dir)
jobs <- code$pilot_slurm(config, directory, 3L)
check(all(vapply(jobs, function(f) system2("bash", c("-n", shQuote(f))) == 0L, logical(1))), "Slurm scripts parse")
lines <- readLines(jobs[[1L]])
check(any(grepl("--array=1-3%2", lines, fixed = TRUE)) && any(grepl("/usr/bin/time -v", lines, fixed = TRUE)),
      "two-owner concurrency and peak RSS timing retained")
check(!any(grepl("validation|calibration.R", unlist(lapply(jobs, readLines)))), "generated scripts invoke isolated pilot only")

# The optimized exact helper must agree with the package's direct formula on
# a small analytical fixture; no patients or candidate search simulations.
small <- spec; small$candidates <- 140L; small$eta_grid <- .93; small$theta_U_grid <- .45
small <- kernel(".calibration_search_config")(small)
fast <- code$.aim2_local_candidates(small)
slow <- tsahec::prepare_calibration_candidates(small)
check(identical(fast, slow), "reused optimized PreP and reference screening equal direct package calculation")

reference <- readRDS(file.path(root, "results/section42_server_smoke/20261104_local_wH0Stn/batch/batch_spec.rds"))
records <- read.csv(file.path(root, "results/section42_server_smoke/20261104_local_wH0Stn/batch/trial_records.csv"), stringsAsFactors = FALSE)
check(all(vapply(fast$candidates, function(c) identical(c$target_rule$mapping$x, 29:44) &&
  any(c$target_rule$mapping$M == 0L), logical(1))), "all continuation paths and M0 retained")
# Deterministic zero-valued baseline frames are unit fixtures, not newly
# sampled patients. Exercise the real R50 public batch/context interface.
scenarios <- reference$scenarios
reservoir_fixture <- function(scenario, streams) {
  frame <- function(n, prefix) {
    x <- as.data.frame(setNames(rep(list(rep(0, n)), 6L), paste0("X", 1:6)))
    cbind(data.frame(id = sprintf(paste0(prefix, "_%04d"), seq_len(n))), x)
  }
  history <- frame(230L, "H"); history$hist_component <- "trial_aligned"
  payload <- list(schema = "tsah_shared_stage2_baselines_v1", capacity_M = 180L,
    scenario_signature = scenario$scenario_signature,
    baseline_streams = streams[c("historical_baselines", "trial_baselines")],
    historical = history, trial_candidates = frame(360L, "T"))
  c(payload, list(reservoir_signature = kernel(".simulation_signature")(payload)))
}
reservoirs <- setNames(lapply(names(scenarios), function(id) {
  setNames(lapply(seq_len(50L), function(i) reservoir_fixture(scenarios[[id]], rng$streams[[id]][[i]])), as.character(1:50))
}), names(scenarios))
unit_rule <- fast$candidates[[1L]]$target_rule
unit_design <- list(planning_config = unit_rule$config, manuscript_commit = fast$config$manuscript_commit,
  kappa = .5, rho_min = .1, alpha_star = .05, xi = .5, source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
context <- list(schema = "tsah_calibration_context_v1", task_namespace = "unit_fixture_pilot", candidate_id = unit_rule$rule_id,
  search_signature = "unit_fixture_search", streams = rng$streams, rng_schedule = rng$schedule, shared_reservoirs = reservoirs)
unit_batch <- tsahec::prepare_trial_batch(unit_rule, unit_design, scenarios, "calibration_debug",
  data.frame(profile_id = "unit_test_R50_interface", R = 50L, B = 1000L, B_boot = 1000L),
  2026110552L, source_files = deps, calibration_context = context)
check(nrow(unit_batch$tasks) == 100L && all(unit_batch$tasks$B == 1000L) && all(unit_batch$tasks$B_boot == 1000L) &&
      unit_batch$test_only && is.null(unit_batch$production_context), "real public interface prepares 100 requested pilot tasks without executing them")
check(identical(unit_batch$streams, rng$streams) && identical(unit_batch$calibration_context$shared_reservoirs, reservoirs),
      "shared baselines and all named streams bound to batch")
context$shared_reservoirs$H0[[1L]]$historical$X1[1L] <- 1
rejects(tsahec::prepare_trial_batch(unit_rule, unit_design, scenarios, "calibration_debug",
  data.frame(profile_id = "unit_test_R50_interface", R = 50L, B = 1000L, B_boot = 1000L),
  2026110552L, source_files = deps, calibration_context = context), "modified shared reservoir rejected before trials")
id <- reference$target_rule$rule_id
preparation <- list(candidates = setNames(list(list(eta = .93, theta_U = .45, target_rule = reference$target_rule)), id))
table <- code$pilot_report(records, preparation)
g <- tsahec::summarize_trial_records(records)$groups
check(nrow(table) == 2L && all(table$test_only) && all(table$validation_status == "not_performed") &&
      all(table$calibration_status == "not_calibrated"), "saved audit summarized with pilot qualification")
for (scenario in c("H0", "H1")) {
  r <- records[records$scenario_id == scenario, ]; t <- table[table$scenario == scenario, ]
  successes <- sum(r$phi_pos)
  bounds <- stats::binom.test(successes, nrow(r))$conf.int
  check(t$early_positive == sum(r$stage1_positive) && t$ate_positive == sum(r$stage2_positive) &&
        t$total_positive == successes && t$pi_plus == successes/nrow(r) &&
        abs(t$mc_lower - bounds[1L]) < 1e-12 && abs(t$mc_upper - bounds[2L]) < 1e-12 &&
        t$mean_new_enrollment == mean(r$n_new), paste(scenario, "two paths, bounds and enrollment independently recomputed"))
}
missing <- records; missing[1L, c("status", "path")] <- c("not_started", NA_character_)
numeric <- c("phi_pos", "phi2", "stage1_positive", "stage2_positive", "n_new", "true_ate")
missing[1L, numeric] <- NA_real_
missing[1L, c("stage2_started", "ci_available")] <- NA
m <- code$pilot_report(missing, preparation)
check(is.na(m$pi_plus[m$scenario == "H0"]) && is.na(m$mean_new_enrollment[m$scenario == "H0"]) &&
      m$unresolved[m$scenario == "H0"] == 1L, "pending requested record remains unknown with missing mean")

# Pure dispatcher/resume contract using a synthetic stand-in, not a trial.
# The public worker offers no fixture/test-runner override argument.
unit <- new.env(parent = globalenv()); sys.source(file.path(directory, "pilot.R"), unit); unit$pilot_load(directory)
unit$pilot_read <- function(...) list(marker = "fixture")
called <- 0L
unit$pilot_worker <- function(plan, slot) { called <<- called + 1L; stopifnot(plan$marker == "fixture", slot == "1") }
unit$pilot_main(c("worker", "synthetic-plan", "1"), directory)
check(called == 1L && !"test_runner" %in% names(formals(code$pilot_worker)), "dispatcher calls pilot worker without public fake-runner bypass")
rejects(code$pilot_worker(list(batches = list()), "1"), "out-of-range worker slot rejected")

# Synthetic dispatch/resume: verify the controller's arguments and ownership.
# This is NOT a new complete trial or a second server Slurm verification.
worker <- new.env(parent = globalenv()); sys.source(file.path(directory, "pilot.R"), worker)
invisible(worker$pilot_load(directory))
resume_flags <- logical()
worker$pilot_execute_batch <- function(batch, folder, resume, progress) {
  resume_flags <<- c(resume_flags, resume)
  if (!resume) {
    dir.create(folder)
    saveRDS(list(test_only = TRUE, synthetic = TRUE, attempts = 1L), file.path(folder, "completed.rds"))
  }
  list(synthetic = TRUE)
}
owner_root <- file.path(output, "synthetic_worker"); dir.create(owner_root)
for (name in c("logs", "locks", "candidates")) dir.create(file.path(owner_root, name))
owner_plan <- list(config = list(output_dir = owner_root), batches = list(candidate_fixture = list(synthetic = TRUE)))
env_names <- c("SLURM_JOB_ID", "SLURM_ARRAY_TASK_ID", "OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS")
previous <- Sys.getenv(env_names, unset = NA_character_)
Sys.setenv(SLURM_JOB_ID = "123456", SLURM_ARRAY_TASK_ID = "1", OMP_NUM_THREADS = "1", OPENBLAS_NUM_THREADS = "1", MKL_NUM_THREADS = "1")
worker$pilot_worker(owner_plan, "1")
path <- file.path(owner_root, "candidates/candidate_fixture/completed.rds")
hash_before <- tools::md5sum(path)
worker$pilot_worker(owner_plan, "1")
check(identical(resume_flags, c(FALSE, TRUE)) && identical(hash_before, tools::md5sum(path)) &&
      readRDS(path)$attempts == 1L, "controller dispatches fresh then resume; synthetic completed file unchanged")
lock <- worker$server_lock(owner_root, "candidate_fixture")
rejects(worker$pilot_worker(owner_plan, "1"), "concurrent second writer rejected")
unlink(lock, recursive = TRUE)
worker$pilot_execute_batch <- function(...) stop("intentional software error")
rejects(worker$pilot_worker(owner_plan, "1"), "software error propagates from batch dispatcher")
check(!dir.exists(file.path(owner_root, "locks/candidate_fixture.lock")), "R error releases owned lock")
Sys.setenv(SLURM_ARRAY_TASK_ID = "2")
rejects(worker$pilot_worker(owner_plan, "1"), "foreign Slurm array slot rejected")
for (i in seq_along(env_names)) {
  if (is.na(previous[[i]])) Sys.unsetenv(env_names[[i]]) else do.call(Sys.setenv, setNames(list(previous[[i]]), env_names[[i]]))
}

# Integrity/read tests use an explicitly synthetic empty-batch plan and the
# small exact-calculation fixture, never a manually asserted formal winner.
reader <- new.env(parent = globalenv()); sys.source(file.path(directory, "pilot.R"), reader)
invisible(reader$pilot_load(directory)); reader$pilot_spec <- function() small
reader_plan <- list(schema = "tsahec_external_121_180_pilot_v1", test_only = TRUE, mode = "exploratory_pilot",
  config = config, preparation = fast, budget = list(R = 50L, B = 1000L, B_boot = 1000L),
  runtime = reader$server_package(), source_fingerprints = reader$server_fingerprint(sort(c(
    kernel("tsah_source_files")("simulation"), reader$pilot_files(directory, deps)))),
  job_scripts = reader$server_fingerprint(jobs), active_formal_source = reader$server_fingerprint(formal_file),
  registry = NULL, batches = list())
old <- options(tsahec.rng_registry_root = registry)
reader_plan$registry <- reader$server_registry(registry)$fingerprints
options(old)
seal <- function(plan) {plan$signature <- NULL; plan$signature <- kernel(".simulation_signature")(plan); plan}
reader_plan <- seal(reader_plan)
plan_path <- file.path(config$output_dir, "pilot_plan.rds")
saveRDS(reader_plan, plan_path)
check(identical(reader$pilot_read(config$output_dir, directory, deps), reader_plan), "sealed test-only plan readback")
bad <- reader_plan; bad$budget$R <- 51L; saveRDS(bad, plan_path)
rejects(reader$pilot_read(config$output_dir, directory, deps), "changed budget invalidates plan")
bad <- seal(bad); saveRDS(bad, plan_path)
rejects(reader$pilot_read(config$output_dir, directory, deps), "rehashed budget still violates frozen pilot contract")
bad <- reader_plan; bad$mode <- "formal_calibration"; bad <- seal(bad); saveRDS(bad, plan_path)
rejects(reader$pilot_read(config$output_dir, directory, deps), "pilot cannot be relabeled as formal")
saveRDS(reader_plan, plan_path)
writeLines(c(readLines(jobs[[1L]]), "# tampered"), jobs[[1L]])
rejects(reader$pilot_read(config$output_dir, directory, deps), "job-script drift prevents resume")

for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta")) suppressMessages(untrace(name, where = asNamespace("stats")))
suppressMessages(untrace("sample.int", where = baseenv()))
check(identical(preserve, tools::md5sum(names(preserve))), "accepted package, existing helpers and engine files unchanged")
write.csv(table, file.path(output, "saved_audit_report.csv"), row.names = FALSE)
jsonlite::write_json(list(checks = n, passed = TRUE, new_trials = 0L, bootstrap_draws = 0L,
  formal_calibration_trials = 0L, validation_trials = 0L), file.path(output, "test_summary.json"),
  auto_unbox = TRUE, pretty = TRUE)
cat("PASS:", n, "local contract checks; zero new trials or bootstrap draws.\n")
