# Contract tests for a NEW prespecified comparison search. No simulated trial,
# patient, prediction draw or bootstrap is generated. Synthetic arithmetic and
# dispatcher success cases remain unit-only and fail the real public validator.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || file.exists(args[[1L]])) stop("Supply a NEW local test directory.")
dir.create(args[[1L]], recursive = TRUE); output <- normalizePath(args[[1L]])
root <- normalizePath(".")
.libPaths(c(file.path(root, "results/package_smoke/20261103_local01/library"), file.path(root, ".prototype-lib"), .libPaths()))
code <- new.env(parent = globalenv()); directory <- file.path(root, "scripts/server_comparison_calibration")
sys.source(file.path(directory, "comparison.R"), code); deps <- code$comparison_load(directory)
kernel <- code$cmp_kernel
n <- 0L
check <- function(x, label) {n <<- n + 1L; if (!isTRUE(x)) stop("Comparison test failed: ", label); cat("PASS", label, "\n")}
rejects <- function(expr, label) check(inherits(tryCatch({force(expr); NULL}, error = identity), "error"), label)
protected <- tools::md5sum(c(list.files(file.path(root, "R"), recursive = TRUE, full.names = TRUE), deps,
  file.path(root, "results/package_smoke/20261103_local01/dist/tsahec_0.1.0.tar.gz"),
  list.files(file.path(root, "scripts/server_pilot121_180"), full.names = TRUE)))
check(code$server_package()$provenance$version == "0.1.0", "accepted installed package retained")
spec <- code$comparison_spec()
check(identical(spec$search_config$candidates, 121:180) && length(spec$search_config$eta_grid) * length(spec$search_config$theta_U_grid) == 36L &&
      identical(spec$budget, list(R = 2000L, B = 1000L, B_boot = 1000L)) && spec$validation_R == 0L,
      "entire approved comparison grid, R2000 and no validation")
check(spec$role == "prespecified_comparison_calibration" && spec$search_config$grid_scope == "debug_subgrid",
      "external comparison qualification distinct from legacy non-primary mapping enum")
main <- readRDS(file.path(root, "results/batch12_preflight/20261027_batch12/preparation.rds"))
kernel(".production_calibration_profile")(main, spec$budget, "formal_calibration")
check(TRUE, "original primary formal profile still accepts original full grid")
scenarios <- list(H0 = tsahec::prepare_simulation_scenario("H0"), H1 = tsahec::prepare_simulation_scenario("H1"))
design <- list(manuscript_commit = spec$search_config$manuscript_commit, kappa = .5, rho_min = .1,
  alpha_star = .05, xi = .5, source_model = "six_main_effects", cc_cap_rule = "M", test_only = FALSE)
rejects(code$comparison_profile(main, design, scenarios, spec$budget), "comparison refuses the primary grid as its own specification")
rejects(code$comparison_validate_search(list(mode = "formal_calibration", test_only = FALSE)), "manual formal label is insufficient")
cp <- kernel("cp_program_bounds")
check(cp(80L, 0L, 2000L)$U <= .05 && cp(81L, 0L, 2000L)$U > .05 &&
      cp(1636L, 0L, 2000L)$L >= .80 && cp(1635L, 0L, 2000L)$L < .80, "original R2000 exact MC boundaries unchanged")

# Trap any accidental stochastic patient/numeric work after package startup.
invisible(loadNamespace("parallel"))
for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta")) suppressMessages(trace(name,
  quote(stop("Comparison contract tests forbid stochastic draws.")), print = FALSE, where = asNamespace("stats")))
suppressMessages(trace("sample.int", quote(stop("Comparison tests forbid resampling.")), print = FALSE, where = baseenv()))
registry_env <- new.env(parent = globalenv())
sys.source(file.path(root, "scripts/server_calibration/build_rng_registry.R"), registry_env)
input <- file.path(output, "prior_input"); dir.create(input)
file.copy(file.path(root, "results/section42_server_smoke/20261104_local_wH0Stn/batch/rng_schedule.csv"), file.path(input, "rng_schedule.csv"))
registry <- file.path(output, "registry"); registry_env$build_server_rng_registry(registry, input)
main_config <- jsonlite::read_json(file.path(root, "scripts/server_calibration/config.example.json"), simplifyVector = TRUE)
main_config$master_seed <- 2026110551L; main_config$output_dir <- file.path(output, "main_run"); main_config$prior_rng_dir <- registry
main_file <- file.path(output, "main.json")
jsonlite::write_json(main_config, main_file, auto_unbox = TRUE, null = "null")
config <- jsonlite::read_json(file.path(directory, "config.example.json"), simplifyVector = TRUE)
config$output_dir <- file.path(output, "comparison_plan"); config$prior_rng_dir <- registry; config$active_formal_config <- main_file
config_file <- file.path(output, "comparison.json")
put <- function(x) jsonlite::write_json(x, config_file, auto_unbox = TRUE, null = "null")
put(config); config <- code$comparison_config(config_file)
check(config$master_seed == 2026110553L && config$workers == 2L, "new explicit comparison seed and resources accepted")
before <- if (exists(".Random.seed", .GlobalEnv)) .Random.seed else NULL
rng <- code$comparison_rng(config)
after <- if (exists(".Random.seed", .GlobalEnv)) .Random.seed else NULL
check(identical(before, after) && nrow(rng$rng$schedule) == 44000L && nrow(rng$main_reserved_schedule) == 44000L &&
      nrow(rng$pilot_reserved_schedule) == 1100L, "RNG preflight reserves states only and preserves caller RNG")
check(!any(rng$rng$schedule$rng_state %in% c(rng$main_reserved_schedule$rng_state, rng$pilot_reserved_schedule$rng_state)),
      "new comparison states disjoint from submitted main and old pilot reservations")
rejects(kernel("make_production_component_streams")(config$master_seed, 2000L, "calibration", rng$rng$schedule$rng_state), "own registered states cannot be reused")
for (seed in c(2026110551L, 2026110552L)) {
  bad <- config; bad$master_seed <- seed; put(bad)
  rejects(code$comparison_config(config_file), "active main/pilot seeds refused")
}
bad <- config; bad$output_dir <- main_config$output_dir; put(bad)
rejects(code$comparison_config(config_file), "original task directory cannot be overwritten")
bad <- config; bad$R <- 50L; put(bad)
rejects(code$comparison_config(config_file), "undeclared R override rejected")
put(config); dir.create(config$output_dir)
jobs <- code$comparison_slurm(config, directory, c("a", "b", "c"))
check(all(vapply(jobs, function(f) system2("bash", c("-n", shQuote(f))) == 0L, logical(1))), "generated Slurm scripts parse")
check(any(grepl("--array=1-3%2", readLines(jobs[[1L]]), fixed = TRUE)) &&
      any(grepl("/usr/bin/time -v", readLines(jobs[[1L]]), fixed = TRUE)) &&
      !any(grepl("validation|calibration.R", unlist(lapply(jobs, readLines)))), "separate two-owner array, RSS timing and comparison-only dispatcher")

# Isolate profile postconditions with a local validator stand-in. The actual
# public validator rejects this intentionally incomplete unit preparation.
unit <- new.env(parent = globalenv()); sys.source(file.path(directory, "comparison.R"), unit); invisible(unit$comparison_load(directory))
original_kernel <- unit$cmp_kernel
unit$cmp_kernel <- function(name) if (name == "validate_calibration_preparation") function(...) invisible(TRUE) else original_kernel(name)
stub_preparation <- list(config = spec$search_config, threshold_pair_count = 36L)
unit$comparison_profile(stub_preparation, design, scenarios, spec$budget)
check(TRUE, "isolated comparison profile accepts exact predeclared specification")
rejects(code$comparison_profile(stub_preparation, design, scenarios, spec$budget), "public profile rejects incomplete unit preparation")
bad <- stub_preparation; bad$config$candidates <- 120:180
rejects(unit$comparison_profile(bad, design, scenarios, spec$budget), "comparison range cannot expand silently")
bad <- stub_preparation; bad$threshold_pair_count <- 35L
rejects(unit$comparison_profile(bad, design, scenarios, spec$budget), "omitted threshold pair rejected")
rejects(unit$comparison_profile(stub_preparation, design, scenarios, list(R = 50L, B = 1000L, B_boot = 1000L)), "R50 cannot qualify as comparison calibration")
bad_design <- design; bad_design$test_only <- TRUE
rejects(unit$comparison_profile(stub_preparation, bad_design, scenarios, spec$budget), "pilot qualification cannot become production by assertion")

# Synthetic complete requested records for pure MC/ranking arithmetic only.
# These are never passed to the real production dispatcher/qualified adapter.
ids <- main$shortlist_ids[1:2]
synthetic <- list(calibration_id = "unit_fixture_comparison", unit_test = TRUE,
  role = spec$role, specification = spec, search_signature = "unit_fixture_search",
  source_fingerprints = code$server_fingerprint(deps), runtime_environment = kernel(".batch4_environment")(),
  base_design_spec = design, scenarios = scenarios, budget = spec$budget, preparation = main, batches = list())
synthetic$preparation$shortlist_ids <- ids
requested <- lapply(ids, function(id) {
  task <- data.frame(task_id = paste(id, rep(c("H0", "H1"), each = 2000L), rep(1:2000, 2), sep = "__"),
    candidate_id = id, rule_id = id, scenario_id = rep(c("H0", "H1"), each = 2000L),
    replicate_id = rep(1:2000, 2), phase = "calibration", profile_id = "unit_test_comparison",
    search_signature = synthetic$search_signature, B = 1000L, B_boot = 1000L, stringsAsFactors = FALSE)
  synthetic$batches[[id]] <<- list(tasks = task, production_context = list(unit_fixture = TRUE))
  r <- kernel(".batch4_blank_records")(list(tasks = task))
  r$status <- "completed"; r$x <- 0L; r$M <- NA_real_; r$n_s <- 68L; r$n_e <- r$n_cc <- 0L; r$n_new <- 68L
  r$path <- "stage1_futility"; r$stage2_started <- FALSE; r$phi2 <- NA_real_
  r$phi_pos <- r$stage1_positive <- r$stage2_positive <- 0L; r$true_ate <- ifelse(r$scenario_id == "H0", 0, .15)
  r$ci_available <- FALSE
  for (s in c("H0", "H1")) {
    positive <- which(r$scenario_id == s)[seq_len(if (s == "H0") 80L else 1636L)]
    r$x[positive] <- 45L; r$path[positive] <- "stage1_early_positive"; r$phi_pos[positive] <- r$stage1_positive[positive] <- 1L
  }
  r
})
records <- do.call(rbind, requested); rownames(records) <- NULL
decision <- code$comparison_recompute(synthetic, records, TRUE)
check(decision$status == "completed_with_winner" && length(decision$selected_candidate_id) == 1L,
      "synthetic complete R2000 counts naturally satisfy original MC conditions")
assessment <- decision$arithmetic$assessment
check(all(assessment$r0 == 80L) && all(assessment$r1 == 1636L) && all(assessment$R0 == 2000L) &&
      all(assessment$R1 == 2000L) && all(abs(assessment$U0 - stats::binom.test(80L,2000L)$conf.int[2L]) < 1e-12) &&
      all(abs(assessment$L1 - stats::binom.test(1636L,2000L)$conf.int[1L]) < 1e-12), "counts and MC bounds independently reproduce")
rank_expected <- with(assessment, order(expected_enrollment_h1, -pi1_rank, max_M, mean_M, eta, theta_U))
check(identical(decision$arithmetic$selection$ranking$candidate_id, assessment$candidate_id[rank_expected]), "entire unrounded tie-break independently reproduces")
check(is.null(code$comparison_recompute(synthetic, records, FALSE)$selected_candidate_id), "incomplete execution cannot select a winner")
bad <- records
for (id in ids) {
  k <- which(bad$candidate_id == id & bad$scenario_id == "H0" & bad$phi_pos == 0L)[1L]
  bad$x[k] <- 45L; bad$path[k] <- "stage1_early_positive"; bad$phi_pos[k] <- bad$stage1_positive[k] <- 1L
}
no_winner <- code$comparison_recompute(synthetic, bad, TRUE)
check(no_winner$status == "no_admissible_design" && is.null(no_winner$selected_candidate_id), "MC failure preserves genuine NULL winner")
rejects(code$comparison_recompute(synthetic, records[-1L, ], TRUE), "missing requested task rejected")
rejects(code$comparison_recompute(synthetic, rbind(records, records[1L, ]), TRUE), "duplicate requested task rejected")
bad <- records; bad$phi_pos[1L] <- 2L
rejects(code$comparison_recompute(synthetic, bad, TRUE), "unknown or inconsistent completed decision rejected")
bad <- records; bad$B[1L] <- 50L
rejects(code$comparison_recompute(synthetic, bad, TRUE), "mixed numerical budget rejected")
summary <- code$comparison_summary(synthetic, records)
check(nrow(summary) == 4L && all(summary$early_positive == summary$positive_count) && all(summary$ate_positive == 0L) &&
      all(summary$mean_new_enrollment == 68L) && all(summary$validation_status == "not_performed"), "both paths and enrollment correctly summarized")
mixed <- records
k <- which(mixed$candidate_id == ids[1L] & mixed$scenario_id == "H1" & mixed$phi_pos == 1L)[1L]
m <- main$candidates[[ids[1L]]]$target_rule$mapping$M[match(41L, main$candidates[[ids[1L]]]$target_rule$mapping$x)]
mixed$x[k] <- 41L; mixed$M[k] <- m; mixed$n_e[k] <- mixed$n_cc[k] <- m; mixed$n_new[k] <- 68L + 2L*m
mixed$stage2_started[k] <- TRUE; mixed$path[k] <- "stage2_completed"; mixed$phi2[k] <- 1L
mixed$stage1_positive[k] <- 0L; mixed$stage2_positive[k] <- 1L
mix_decision <- code$comparison_recompute(synthetic, mixed, TRUE)
mix_summary <- code$comparison_summary(synthetic, mixed)
g <- mix_summary[mix_summary$candidate_id == ids[1L] & mix_summary$scenario_id == "H1", ]
check(g$early_positive == 1635L && g$ate_positive == 1L && g$positive_count == 1636L &&
      abs(g$mean_new_enrollment - (68 + 2*m/2000)) < 1e-12 &&
      mix_decision$selected_candidate_id == ids[2L], "ATE-positive and actual enrollment alter first ranking tier correctly")
map <- main$candidates[[ids[1L]]]$target_rule$mapping
zero <- records; k <- which(zero$candidate_id == ids[1L] & zero$scenario_id == "H0" & zero$phi_pos == 0L)[1L]
zero$x[k] <- map$x[which(map$M == 0L)[1L]]; zero$M[k] <- 0L; zero$path[k] <- "continuation_M0"
check(!is.null(code$comparison_recompute(synthetic, zero, TRUE)$selected_candidate_id), "continuation M0 retained without Stage2 or extra enrollment")
bad <- mixed; bad$M[which(bad$stage2_started)[1L]] <- m+1L
rejects(code$comparison_recompute(synthetic, bad, TRUE), "Stage2 M must equal its candidate mapping")
pending <- records; k <- which(pending$candidate_id == ids[1L] & pending$scenario_id == "H1")[1L]
pending$status[k] <- "not_started"; pending$path[k] <- NA_character_
for (f in c("phi_pos", "phi2", "stage1_positive", "stage2_positive", "n_new", "true_ate")) pending[[f]][k] <- NA_real_
pending$stage2_started[k] <- pending$ci_available[k] <- NA
p <- code$comparison_recompute(synthetic, pending, TRUE)
a <- p$arithmetic$assessment[p$arithmetic$assessment$candidate_id == ids[1L], ]
check(p$status == "incomplete_execution" && is.null(p$selected_candidate_id) && a$u1 == 1L &&
      is.na(a$expected_enrollment_h1), "unknown requested outcome preserves missing enrollment and blocks all selection")

# Successful evidence/adapter exercise is INTERNAL unit-only. The real search
# validator still rejects these records; no public fixture override exists.
adapter_unit <- new.env(parent = globalenv()); sys.source(file.path(directory, "comparison.R"), adapter_unit); invisible(adapter_unit$comparison_load(directory))
adapter_unit$comparison_validate_search <- function(search, ...) stopifnot(isTRUE(search$unit_test))
scan <- list(complete = TRUE, records = records, checkpoint_manifest = data.frame(unit_fixture = TRUE))
context <- list(search = synthetic, root = "unit_fixture_not_a_server_run")
adapter_unit$comparison_scan <- function(...) scan
e <- adapter_unit$comparison_evidence(context, scan)
verified <- adapter_unit$comparison_adapter(e, context)
check(verified$verified && !is.null(verified$frozen_winner) &&
      !verified$primary_validation_compatible && verified$validation_status == "not_performed", "internal synthetic winner and comparison freeze handoff")
rejects(code$comparison_evidence(context, scan), "public producer refuses synthetic search before producing evidence")
rejects(code$comparison_adapter(e, context), "public adapter refuses synthetic search despite asserted production metadata")
rejects(kernel(".validate_production_calibration_search")(synthetic), "primary validator remains closed to comparison or unit schemas")
reseal <- function(x) {x$signature <- NULL; x$signature <- kernel(".simulation_signature")(x); x}
bad <- e; bad$selected_candidate_id <- "manual-winner"; bad <- reseal(bad)
rejects(adapter_unit$comparison_adapter(bad, context), "rehashed manual winner fails independent recomputation")
bad <- e; bad$requested_trial_records$phi_pos[1L] <- 0L; bad <- reseal(bad)
rejects(adapter_unit$comparison_adapter(bad, context), "rehashed record changes fail checkpoint recomputation")
bad <- e; bad$specification$budget$R <- 50L; bad <- reseal(bad)
rejects(adapter_unit$comparison_adapter(bad, context), "rehashed evidence budget drift detected")
bad <- e; bad$checkpoint_manifest$unit_fixture <- FALSE; bad <- reseal(bad)
rejects(adapter_unit$comparison_adapter(bad, context), "checkpoint manifest drift detected")
null_scan <- scan; null_scan$records <- records; null_scan$complete <- FALSE
incomplete_evidence <- adapter_unit$comparison_evidence(context, null_scan)
check(incomplete_evidence$status == "incomplete_execution" && is.null(incomplete_evidence$selected_candidate_id), "incomplete producer cannot pass winner to adapter")

# Read-only manifest checks with copied source fixtures, never the live code.
fixture_code <- file.path(output, "copied_source"); dir.create(fixture_code)
for (f in c("comparison.R", "comparison_contract.R", "submit_comparison.sh", "prepare.sbatch")) file.copy(file.path(directory, f), file.path(fixture_code, f))
dir.create(file.path(fixture_code, "dependencies")); file.copy(deps, file.path(fixture_code, "dependencies", basename(deps)))
fixture_deps <- file.path(fixture_code, "dependencies", basename(deps))
dummy <- file.path(config$output_dir, "search_spec.rds"); saveRDS(list(unit_fixture = TRUE), dummy)
manifest <- list(schema = "tsahec_comparison_calibration_plan_v1", role = spec$role, specification = spec,
  config = config, budget = spec$budget, package = code$server_package(),
  external_sources = code$server_fingerprint(code$comparison_files(fixture_code, fixture_deps)),
  artifacts = code$server_fingerprint(c(dummy, jobs)), registry = rng$registry,
  active_formal_source = code$server_fingerprint(main_file), candidate_ids = "unit_fixture", search_signature = "unit_fixture")
write_manifest <- function(x) {
  x$signature <- NULL; x$signature <- kernel(".simulation_signature")(x)
  saveRDS(x, file.path(config$output_dir, "comparison_manifest.rds"))
}
write_manifest(manifest)
check(is.list(code$comparison_read_manifest(config$output_dir, fixture_code, fixture_deps)), "lightweight frozen manifest readback")
rejects(code$comparison_read(config$output_dir, fixture_code, fixture_deps), "full public read rejects manual search under a consistent manifest")
bad <- manifest; bad$budget$R <- 50L; write_manifest(bad)
rejects(code$comparison_read_manifest(config$output_dir, fixture_code, fixture_deps), "rehashed plan cannot change R2000")
write_manifest(manifest)
saveRDS(list(unit_fixture = FALSE), dummy)
rejects(code$comparison_read_manifest(config$output_dir, fixture_code, fixture_deps), "immutable search artifact change detected")
saveRDS(list(unit_fixture = TRUE), dummy)
copied <- file.path(fixture_code, "comparison_contract.R")
bytes <- readBin(copied, "raw", file.info(copied)$size); writeBin(c(bytes, charToRaw("\n")), copied)
rejects(code$comparison_read_manifest(config$output_dir, fixture_code, fixture_deps), "comparison source drift prevents mixed resume")
writeBin(bytes, copied)
bytes <- readBin(main_file, "raw", file.info(main_file)$size); writeBin(c(bytes, charToRaw("\n")), main_file)
rejects(code$comparison_read_manifest(config$output_dir, fixture_code, fixture_deps), "active formal reservation source drift detected")
writeBin(bytes, main_file)

# Fresh/resume dispatcher and lock controls; stand-in never calls a DGP.
worker <- new.env(parent = globalenv()); sys.source(file.path(directory, "comparison.R"), worker); invisible(worker$comparison_load(directory))
work <- file.path(output, "synthetic_dispatch"); dir.create(work)
for (s in c("logs", "locks", "candidates")) dir.create(file.path(work, s))
worker_context <- list(root = work, search = list(batches = list(candidate_a = list(synthetic = TRUE))))
resume <- logical(); fail <- FALSE
worker$comparison_execute <- function(batch, path, resume_flag, progress) {
  resume <<- c(resume, resume_flag)
  if (fail) stop("intentional software error")
  if (!resume_flag) {dir.create(path); saveRDS(list(unit_fixture = TRUE, attempts = 1L), file.path(path, "completed.rds"))}
}
vars <- c("SLURM_JOB_ID", "SLURM_ARRAY_TASK_ID", "OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS")
saved_env <- Sys.getenv(vars, unset = NA_character_)
Sys.setenv(SLURM_JOB_ID = "123456", SLURM_ARRAY_TASK_ID = "1", OMP_NUM_THREADS = "1", OPENBLAS_NUM_THREADS = "1", MKL_NUM_THREADS = "1")
worker$comparison_worker(worker_context, "1")
hash <- tools::md5sum(file.path(work, "candidates/candidate_a/completed.rds"))
worker$comparison_worker(worker_context, "1")
check(identical(resume, c(FALSE, TRUE)) && identical(hash, tools::md5sum(names(hash))), "fresh/resume dispatched with synthetic completed file unchanged")
lock <- worker$server_lock(work, "candidate_a")
rejects(worker$comparison_worker(worker_context, "1"), "second concurrent writer refused")
unlink(lock, recursive = TRUE); fail <- TRUE
rejects(worker$comparison_worker(worker_context, "1"), "software error propagates")
check(!dir.exists(file.path(work, "locks/candidate_a.lock")), "failed R worker releases its lock")
Sys.setenv(SLURM_ARRAY_TASK_ID = "2")
rejects(worker$comparison_worker(worker_context, "1"), "wrong array slot refused")
for (i in seq_along(vars)) if (is.na(saved_env[i])) Sys.unsetenv(vars[i]) else do.call(Sys.setenv, setNames(list(saved_env[i]), vars[i]))

for (name in c("rnorm", "rbinom", "runif", "rchisq", "rgamma", "rbeta")) suppressMessages(untrace(name, where = asNamespace("stats")))
suppressMessages(untrace("sample.int", where = baseenv()))
check(identical(protected, tools::md5sum(names(protected))), "package, statistical engine, primary controller and old pilot files unchanged")
jsonlite::write_json(list(checks = n, passed = TRUE, new_complete_trials = 0L, bootstrap_draws = 0L,
  primary_calibration_trials = 0L, comparison_calibration_trials = 0L, independent_validation_trials = 0L,
  synthetic_success_is_not_formal_evidence = TRUE), file.path(output, "test_summary.json"), auto_unbox = TRUE, pretty = TRUE)
write.csv(summary, file.path(output, "synthetic_unit_arithmetic_summary.csv"), row.names = FALSE)
cat("PASS:", n, "comparison contract checks; zero complete trial/bootstrap executions.\n")
