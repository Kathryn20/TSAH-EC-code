# Metadata/closure tests only: no patient generation, forecasts, trials or bootstrap.
stopifnot(requireNamespace("tsahec", quietly = TRUE))
ns <- asNamespace("tsahec")
accepted <- file.path(getwd(), "exports/TSAH-EC-supplementary-RCC-20261124/TSAH-EC-supplementary")
if (!dir.exists(accepted)) accepted <- getwd() # Unpacked bundle contains the identical helpers directly in R/.
unit <- new.env(parent = globalenv()); unit$.aim1_shift_root <- getwd(); unit$.aim1_rcc_root <- getwd()
for (file in c("R/simulation/aim1_rcc_engine.R", "R/simulation/aim1_rcc.R")) {
  sys.source(file.path(accepted, file), envir = unit)
}
sys.source("R/simulation/aim1_shift_rcc.R", envir = unit)
fixture <- new.env(parent = baseenv())
sys.source("tests/supplementary/fixtures_controller.R", envir = fixture)
saved <- fixture$supplementary_controller_fixture$plan
before_rng <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
before_packet_body <- body(ns$.aim1_build_packet)
before_profile_body <- body(ns$.aim1_sensitivity_profile)
checks <- character()
check <- function(name, ...) { stopifnot(...); checks <<- c(checks, name); cat("PASS:", name, "\n") }
fails <- function(expr, pattern = NULL) {
  result <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(result, "error"))
  if (!is.null(pattern)) stopifnot(grepl(pattern, conditionMessage(result)))
  invisible(result)
}
temporary <- tempfile("aim1-x5-metadata-", tmpdir = tempdir()); dir.create(temporary)
keys <- unit$.shift_keys; seeds <- setNames(2026112591:2026112592, keys)
config <- unit$aim1_shift_rcc_config(file.path(temporary, "review"),
  file.path(temporary, "primary"), file.path(temporary, "supplementary"), file.path(temporary, "run"), seeds)
preview <- unit$aim1_shift_rcc_preview(config)
check("40 batches / 8000 packets / 16000 paired-method analyses",
  nrow(preview) == 40L, identical(as.integer(preview$batch_id), 1:40),
  sum(preview$packets) == 8000L, sum(preview$method_executions) == 16000L,
  all(preview$methods == "support|planning_only"), all(preview$method_executions == 400L))
check("four scenario cells retain 2000 global replicates and exact deltas",
  identical(preview$plan_key[c(1, 21)], keys),
  identical(preview$scenario_id[c(1, 11, 21, 31)], rep(c("H0", "H1"), 2)),
  identical(preview$stage2_x5_mean[c(1, 21)], c(.25, .50)),
  all(preview$replicate_last - preview$replicate_first + 1L == 200L))
bad <- config; bad$R <- 2001L; fails(unit$aim1_shift_rcc_preview(bad), "changed")
bad_seeds <- seeds; bad_seeds[2] <- bad_seeds[1]
fails(unit$aim1_shift_rcc_config(config$validation_review_dir, config$primary_results_dir,
  config$supplementary_results_dir, config$output_dir, bad_seeds), "distinct")
for (path in c(config$primary_results_dir, config$supplementary_results_dir,
    file.path(config$primary_results_dir, "nested"),
    file.path(config$primary_results_dir, "..", basename(config$primary_results_dir), "nested"))) {
  fails(unit$aim1_shift_rcc_config(config$validation_review_dir, config$primary_results_dir,
    config$supplementary_results_dir, path, seeds), "separate")
}
check("changed budgets, duplicate seeds and input-directory writes rejected", TRUE)
build_plan <- function(key) {
  p <- saved; p$spec$R <- 2000L; p$spec$methods <- c("support", "planning_only")
  p$spec$sensitivity <- key; p$spec$output_dir <- file.path(temporary, "packets", key)
  p$spec$settings <- setNames(list(list(lambda = .5, baseline_profile = "mild_baseline_shift")), key)
  p$tasks <- expand.grid(replicate_id = 1:2000, scenario_id = c("H0", "H1"),
    setting_id = key, KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  p$tasks$task_id <- paste(key, p$tasks$scenario_id, sprintf("%05d", p$tasks$replicate_id), sep = "__")
  p$tasks$packet_id <- paste0("unit_", p$tasks$task_id)
  p$signature <- paste0("UNIT_METADATA_", key); p$plan_id <- paste0("unit_", key)
  p$validation_handoff <- list(calibration_id = "UNIT_METADATA_CALIBRATION",
    validation_id = "UNIT_METADATA_VALIDATION", frozen_design_id = "UNIT_METADATA_DESIGN",
    rule_id = "UNIT_METADATA_RULE")
  p$unit_test <- TRUE; p
}
plans <- setNames(lapply(keys, build_plan), keys)
tasks <- unit$.shift_assignments(plans, preview)
check("task manifest has no cross-scenario conduct sharing or duplicate IDs",
  nrow(tasks) == 8000L, !anyDuplicated(tasks$task_id), !anyDuplicated(tasks$packet_id),
  all(is.na(tasks$conduct_id)), all(table(tasks$plan_key, tasks$scenario_id) == 2000L),
  identical(as.integer(table(factor(tasks$batch_id, levels = 1:40))), rep(200L, 40L)))
bad <- plans; bad[[2]]$tasks$packet_id[1] <- plans[[1]]$tasks$packet_id[1]
fails(unit$.shift_assignments(bad, preview), "duplicate")
bad <- plans; bad[[1]]$tasks <- bad[[1]]$tasks[-1, ]
fails(unit$.shift_assignments(bad, preview), "Missing")
check("duplicate and missing task manifests rejected", TRUE)

engine <- unit$.shift_compose_engine(ns)
for (key in keys) {
  input <- list(validation_dir = config$validation_dir, output_dir = file.path(temporary, "spec", key),
    master_seed = seeds[[key]], R = 2000L, scenario_ids = c("H0", "H1"),
    prior_rng_schedule_files = character(), M_source = "validated_aim2", sensitivity = key)
  receipt <- list(x = 42L, M = 155L, B = 1000L, B_boot = 1000L,
    manuscript_commit = ns$design_reference_parameters()$manuscript_commit, workflow_dir = config$validation_dir)
  spec <- engine$.aim1_spec(engine$.aim1_validated_spec(input, receipt))
  check(paste("validated specification closure routing", key),
    spec$n_S == 70L, spec$n_H == 300L, spec$x == 42L, spec$M == 155L,
    identical(spec$methods, c("support", "planning_only")), spec$sensitivity == key,
    identical(names(spec$settings), key), spec$settings[[key]]$baseline_profile == "mild_baseline_shift")
}
for (key in keys) {
  profile <- engine$.aim1_sensitivity_profile(key)
  check(paste("isolated profile", key),
    identical(profile$methods, c("support", "planning_only")),
    profile$stage2_x5_mean == unit$.shift_delta[[key]],
    profile$kappa == .5, profile$rho_min == .1, profile$weight_truncation)
  for (scenario in c("H0", "H1")) {
    base_truth <- saved$truths[[scenario]]
    truth <- engine$.aim1_apply_sensitivity_truth(base_truth, key)
    offset <- base_truth$beta_X[5] * unit$.shift_delta[[key]]
    expected_c <- ns$prototype_trial_marginal_risk(base_truth$beta0 + offset, base_truth$beta_X)
    expected_e <- ns$prototype_trial_marginal_risk(base_truth$beta0 + base_truth$betaT + offset, base_truth$beta_X)
    check(paste("Stage 2 marginal truth", key, scenario),
      identical(truth$beta0, base_truth$beta0), identical(truth$betaT, base_truth$betaT),
      identical(truth$beta_X, base_truth$beta_X),
      abs(truth$stage2_p_c - expected_c) < 1e-12,
      abs(truth$stage2_p_e - expected_e) < 1e-12,
      abs(truth$stage2_ate - expected_e + expected_c) < 1e-12,
      if (scenario == "H0") abs(truth$stage2_ate) < 1e-12 else abs(truth$stage2_ate - .15) > 1e-5)
  }
}
check("old sensitivity profiles and namespace functions remain unchanged",
  identical(engine$.aim1_sensitivity_profile("mild_baseline_shift"), ns$.aim1_sensitivity_profile("mild_baseline_shift")),
  identical(body(ns$.aim1_build_packet), before_packet_body),
  identical(body(ns$.aim1_sensitivity_profile), before_profile_body),
  identical(environment(ns$.aim1_build_packet), ns))

# Exercise the real packet-builder branch with fixed metadata fixtures only.
# Stub data/forecast/allocation functions cannot generate patients or draws.
base <- new.env(parent = ns)
reference_data <- list(stage1 = data.frame(id = "UNIT_STAGE1", X5 = 0),
  historical = data.frame(id = "UNIT_HISTORY", X5 = 1),
  trial_candidates = data.frame(id = c("UNIT_1", "UNIT_2"), X5 = c(-.25, .25)))
base$generate_prototype_data <- function(config, streams, audit) c(reference_data, list(truth = saved$truths[[config$scenario]]))
base$plan_ec_information <- function(stage1, historical, config, stream, audit, capture_bank) {
  stopifnot(identical(stage1, reference_data$stage1), identical(historical, reference_data$historical))
  list(n_cc_plan = 40L, planning_ess = 115)
}
base$design_initial_allocation <- function(...) c("E", "CC")
packet_engine <- unit$.shift_compose_engine(base)
for (key in keys) {
  p <- plans[[key]]
  p$truths <- lapply(saved$truths, engine$.aim1_apply_sensitivity_truth, sensitivity = key)
  task <- ns$.aim1_task(p, key, "H1", 1L)
  p$streams[[task$task_id]] <- list(shared = list(planning_prediction = "UNIT_ONLY", allocation_initial = "UNIT_ONLY"))
  packet <- packet_engine$.aim1_build_packet(p, task)
  check(paste("packet routes Stage 2 X5-only shift", key),
    identical(packet$data$stage1, reference_data$stage1),
    identical(packet$data$historical, reference_data$historical),
    identical(packet$data$trial_candidates$id, reference_data$trial_candidates$id),
    identical(packet$data$trial_candidates$X5, reference_data$trial_candidates$X5 + unit$.shift_delta[[key]]),
    identical(packet$data$truth, task$truth),
    identical(packet$initial_labels, c("E", "CC")))
}

# Resume/failure contracts use completion metadata stubs, never scientific calls.
study <- list(root = file.path(temporary, "resume"), tasks = tasks[tasks$batch_id == 1L, ],
  frozen = list(signature = "UNIT_STUDY"))
dir.create(study$root)
runtime <- new.env(parent = unit)
runtime$.shift_plan <- function(study, key) plans[[key]]
runtime$.shift_read <- function(path) study
runtime$.aim1_rcc_read_completion <- function(...) data.frame(method = c("support", "planning_only"))
runtime$.aim1_rcc_compute_packet <- function(...) stop("compute must not run during completed-task resume")
worker <- unit$.shift_run_batch; environment(worker) <- runtime
fake_engine <- new.env(parent = ns)
fake_engine$validate_aim1_plan <- function(plan) invisible(TRUE)
fake_engine$.aim1_rcc_recheck <- function() invisible(TRUE)
worker(study, 1L, fake_engine)
progress <- readRDS(file.path(study$root, "batches/batch_001/progress.rds"))
check("resume skips all 200 completed packets and final-checks the batch",
  progress$completed_before == 200L, all(progress$tasks$status == "completed"), progress$final_verified)
study$root <- file.path(temporary, "failure"); dir.create(study$root)
runtime$.aim1_rcc_read_completion <- function(...) NULL
runtime$.aim1_rcc_compute_packet <- function(...) stop("UNIT_EXPECTED_FAILURE")
fails(worker(study, 1L, fake_engine), "UNIT_EXPECTED_FAILURE")
progress <- readRDS(file.path(study$root, "batches/batch_001/progress.rds"))
check("execution errors persist as errors, never non-rejections",
  progress$tasks$status[1L] == "execution_error", progress$tasks$error[1L] == "UNIT_EXPECTED_FAILURE",
  !progress$final_verified, !file.exists(file.path(study$root, "collection.rds")))

# Read-back contracts use unsigned scientific authority fixtures only as metadata.
# They cannot pass the genuine original Validation loader or execute a trial.
root <- config$output_dir; dir.create(root); dir.create(file.path(root, "plans"))
metadata_source <- file.path(temporary, "METADATA_ONLY_SOURCE.txt")
writeLines("UNIT metadata source; no scientific engine", metadata_source)
reader_scope <- new.env(parent = unit)
reader_scope$.shift_sources <- function() metadata_source
reader <- unit$.shift_read; environment(reader) <- reader_scope
unit$.aim1_rcc_json(config, file.path(root, "configuration.json"))
unit$.shift_csv(preview, file.path(root, "batch_schedule.csv"))
unit$.shift_csv(tasks, file.path(root, "requested_tasks.csv"))
unit$.shift_csv(data.frame(rng_state = "UNIT_NOT_A_REAL_RNG_STATE"), file.path(root, "rng_schedule.csv"))
for (key in keys) saveRDS(plans[[key]], file.path(root, "plans", paste0(key, ".rds")))
frozen <- list(schema = "tsahec_aim1_x5_shift_study_v1", config = config,
  source = unit$.shift_fp(metadata_source),
  files = unit$.shift_fp(file.path(root, c("configuration.json", "batch_schedule.csv", "requested_tasks.csv", "rng_schedule.csv"))),
  plan_files = unit$.shift_fp(file.path(root, "plans", paste0(keys, ".rds"))),
  inputs = unit$.shift_fp(character()), runtime = ns$.aim1_runtime(), unit_test = TRUE)
frozen$signature <- unit$.shift_sig(frozen); saveRDS(frozen, file.path(root, "frozen.rds"))
unit$.aim1_rcc_json(list(status = "prepared_not_started", batches = 40L, packets = 8000L,
  method_executions_requested = 16000L, component_states = 96000L, study_signature = frozen$signature),
  file.path(root, "preparation.json"))
readback <- reader(root)
check("frozen metadata read-back preserves all 8000 NA conduct IDs",
  identical(readback$tasks$conduct_id, rep(NA_character_, 8000L)),
  isTRUE(all.equal(readback$tasks, tasks, check.attributes = FALSE, tolerance = 0)))
csv <- file.path(root, "requested_tasks.csv")
original_csv <- readBin(csv, "raw", n = file.info(csv)$size)
cat("\n", file = csv, append = TRUE)
fails(reader(root), "drift")
writeBin(original_csv, csv)
writeLines("changed metadata source", metadata_source)
fails(reader(root), "drift")
check("frozen task bytes and source drift both stop read-back", TRUE)
# The old supplementary execution may keep writing progress while its frozen
# inputs and already-reserved states must remain immutable. These are explicit
# metadata fixtures, not genuine validation evidence or actual RNG states.
primary <- config$primary_results_dir; dir.create(primary)
supplementary <- config$supplementary_results_dir; dir.create(supplementary)
write_schedule <- function(path, values) {
  unit$.shift_csv(data.frame(rng_state = values), path); path
}
extra <- write_schedule(file.path(temporary, "extra_64.csv"), paste0("UNIT_EXTRA_", 1:64))
extra_supplementary <- write_schedule(file.path(temporary, "supplementary_extra.csv"), "UNIT_SUPPLEMENTARY_EXTRA")
registry <- write_schedule(file.path(temporary, "registry.csv"), "UNIT_REGISTRY")
invisible(write_schedule(file.path(primary, "rng_schedule.csv"), "UNIT_PRIMARY"))
for (name in c("method_records.csv", "task_status.csv")) writeLines("UNIT_METADATA_ONLY", file.path(primary, name))
unit$.aim1_rcc_json(config, file.path(primary, "configuration.json"))
original <- list(schema = "tsahec_aim1_rcc_study_v1", unit_test = TRUE,
  config = list(expected = config$expected, R = 2000L, validation_dir = config$validation_dir,
    prior_rng_schedule_files = extra),
  source = unit$.shift_fp(metadata_source), files = unit$.shift_fp(character()),
  plan_files = unit$.shift_fp(character()))
original$signature <- unit$.shift_sig(original)
saveRDS(original, file.path(primary, "frozen.rds"))
receipt <- list(study_signature = original$signature, unit_test = TRUE,
  requested_packets = 16000L, completed_packets = 16000L, method_rows = 56000L,
  files = unit$.shift_fp(file.path(primary, c("method_records.csv", "task_status.csv"))))
receipt$signature <- unit$.shift_sig(receipt); saveRDS(receipt, file.path(primary, "collection.rds"))
supp_rng <- file.path(supplementary, "rng_schedule.csv")
states <- paste0("UNIT_NOT_REAL_RNG_", seq_len(256000L))
invisible(write_schedule(supp_rng, states))
unit$.aim1_rcc_json(config, file.path(supplementary, "configuration.json"))
supp <- list(schema = "tsahec_supplementary_study_v1", unit_test = TRUE,
  config = list(expected = config$expected, R = 2000L, validation_dir = config$validation_dir,
    primary_results_dir = primary, prior_rng_schedule_files = extra_supplementary), source = unit$.shift_fp(metadata_source),
  files = unit$.shift_fp(supp_rng), plan_files = unit$.shift_fp(character()),
  inputs = unit$.shift_fp(c(extra, extra_supplementary)))
save_supplement <- function(value) {
  value$signature <- NULL; value$signature <- unit$.shift_sig(value)
  saveRDS(value, file.path(supplementary, "frozen.rds"))
  unit$.aim1_rcc_json(list(status = "prepared_not_started", batches = 120L,
    scenario_analyses = 28000L, component_states = 256000L, study_signature = value$signature),
    file.path(supplementary, "preparation.json"))
  value
}
supp <- save_supplement(supp)
files_before <- unit$.shift_input_files(config)
check("immutable input reader includes all 256000 old supplementary reservations",
  supp_rng %in% files_before, extra %in% files_before,
  all(file.exists(files_before)))
dir.create(file.path(supplementary, "batches"))
saveRDS(list(unit_test = TRUE, status = "growing_metadata"), file.path(supplementary, "batches/progress.rds"))
check("growing original supplementary progress does not change frozen input coverage",
  identical(files_before, unit$.shift_input_files(config)))
prior_scope <- new.env(parent = unit); prior_scope$.aim1_shift_root <- file.path(temporary, "source")
dir.create(file.path(prior_scope$.aim1_shift_root, "provenance"), recursive = TRUE)
local <- write_schedule(file.path(prior_scope$.aim1_shift_root, "provenance/local_test_rng_schedule.csv"), "UNIT_LOCAL")
new_reserved <- write_schedule(file.path(temporary, "new_reserved.csv"), "UNIT_ALREADY_RESERVED")
prior_engine <- new.env(parent = emptyenv()); prior_engine$.aim1_rcc_prior_files <- registry
prior_reader <- unit$.shift_priors; environment(prior_reader) <- prior_scope
priors <- prior_reader(config, prior_engine, reserved = new_reserved)
check("all inherited extra-64, original, current and local reservation paths are retained",
  all(normalizePath(c(extra, extra_supplementary, registry, supp_rng, local, new_reserved,
    file.path(primary, "rng_schedule.csv")), mustWork = TRUE) %in% priors),
  !anyDuplicated(priors))
invisible(write_schedule(supp_rng, states[-length(states)]))
supp$files <- unit$.shift_fp(supp_rng); supp <- save_supplement(supp)
fails(unit$.shift_input_files(config), "256000")
check("incorrect old reservation count is rejected even after metadata rehashing", TRUE)
check("all metadata and numerical-integration tests preserve RNG",
  identical(before_rng, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL))
cat("Checks:", length(checks), "| patient generation/trials/bootstrap/formal prepare: 0/0/0/0\n")
