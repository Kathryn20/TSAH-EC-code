# Package-external production comparison. No package namespace, installed file,
# primary entry point or historical artifact is modified. No command launches
# independent validation. User approved R2000 per candidate/scenario 2026-11-05.
cmp_kernel <- function(name) getFromNamespace(name, "tsahec")

comparison_load <- function(directory) {
  if (!requireNamespace("tsahec", quietly = TRUE)) stop("Use the accepted installed tsahec 0.1.0.")
  dependencies <- if (dir.exists(file.path(directory, "dependencies"))) {
    file.path(directory, "dependencies", c("calibration.R", "run_simulation_aim2.R", "calibration_controller.R"))
  } else c(file.path(directory, "../server_calibration/calibration.R"),
    file.path(directory, "../package/run_simulation_aim2.R"),
    file.path(directory, "../../development/debug/calibration_controller.R"))
  dependencies <- normalizePath(dependencies, mustWork = TRUE)
  helpers <- new.env(parent = asNamespace("tsahec"))
  for (file in dependencies) sys.source(file, helpers)
  names <- c("server_package", "server_count", "server_path", "server_config", "server_registry",
    "server_fingerprint", "server_lock", "server_check_records", ".aim2_local_candidates", "make_calibration_debug_streams")
  for (name in names) assign(name, get(name, helpers), envir = environment(comparison_load))
  sys.source(file.path(directory, "comparison_contract.R"), envir = environment(comparison_load))
  dependencies
}

comparison_files <- function(directory, dependencies) normalizePath(c(
  file.path(directory, c("comparison.R", "comparison_contract.R", "submit_comparison.sh", "prepare.sbatch")), dependencies), mustWork = TRUE)

comparison_config <- function(file) {
  x <- jsonlite::read_json(file, simplifyVector = TRUE)
  fields <- c("calibration_id", "master_seed", "output_dir", "prior_rng_dir", "active_formal_config", "workers", "resources")
  if (!is.list(x) || anyDuplicated(names(x)) || !setequal(names(x), fields)) stop("Use the explicit comparison configuration.")
  cmp_kernel(".batch4_string")(x$calibration_id, "calibration_id")
  if (!startsWith(x$calibration_id, "comparison-")) stop("Use a distinct comparison- calibration ID.")
  x$master_seed <- server_count(x$master_seed, "comparison master_seed")
  x$workers <- server_count(x$workers, "workers", 3L)
  x$output_dir <- server_path(x$output_dir, "output_dir", FALSE)
  x$prior_rng_dir <- server_path(x$prior_rng_dir, "prior_rng_dir")
  x$active_formal_config <- server_path(x$active_formal_config, "active_formal_config")
  formal <- server_config(x$active_formal_config)
  overlap <- function(a, b) startsWith(paste0(a, "/"), paste0(b, "/")) || startsWith(paste0(b, "/"), paste0(a, "/"))
  if (x$master_seed %in% c(formal$master_seed, comparison_spec()$reserved_unexecuted_pilot$seed) ||
      overlap(x$output_dir, formal$output_dir) || overlap(x$output_dir, x$prior_rng_dir)) stop("Comparison needs separate seed/output/registry scope.")
  r <- x$resources
  if (!is.list(r) || !setequal(names(r), c("memory_gb", "hours", "account", "partition"))) stop("Invalid Slurm resources.")
  r$memory_gb <- server_count(r$memory_gb, "memory_gb"); r$hours <- server_count(r$hours, "hours", 336L)
  for (name in c("account", "partition")) if (!is.null(r[[name]]) &&
      (!is.character(r[[name]]) || length(r[[name]]) != 1L || is.na(r[[name]]) ||
       !grepl("^[A-Za-z0-9_-]+$", r[[name]]))) stop("Invalid Slurm option.")
  x$resources <- r
  x
}

comparison_rng <- function(config) {
  old <- options(tsahec.rng_registry_root = config$prior_rng_dir); on.exit(options(old), add = TRUE)
  registry <- server_registry(config$prior_rng_dir)
  prior <- cmp_kernel(".production_prior_states")(registry$paths)
  formal <- server_config(config$active_formal_config)
  # Existing reservations may already appear in prior; only the NEW task must
  # be disjoint. Reconstructing an old reservation is not a new execution.
  main <- cmp_kernel("make_production_component_streams")(formal$master_seed, 2000L, "calibration")
  pilot <- comparison_spec()$reserved_unexecuted_pilot
  reserved_pilot <- make_calibration_debug_streams(pilot$seed, pilot$R, main$schedule$rng_state)
  rng <- cmp_kernel("make_production_component_streams")(config$master_seed, 2000L, "calibration",
    c(prior, main$schedule$rng_state, reserved_pilot$schedule$rng_state))
  list(rng = rng, registry = registry$fingerprints, prior_unique_states = length(prior),
    active_formal_source = server_fingerprint(config$active_formal_config),
    main_reserved_schedule = main$schedule, pilot_reserved_schedule = reserved_pilot$schedule)
}

comparison_preflight <- function(file) {
  package <- server_package(); config <- comparison_config(file); streams <- comparison_rng(config)
  print(list(role = comparison_spec()$role, config = config, specification = comparison_spec(), package = package,
    prior_unique_states = streams$prior_unique_states, main_reserved_states = nrow(streams$main_reserved_schedule),
    unexecuted_pilot_reserved_states = nrow(streams$pilot_reserved_schedule), comparison_states = nrow(streams$rng$schedule),
    comparison_trial_executions = 0L, independent_validation_executions = 0L))
  invisible(streams)
}

comparison_slurm <- function(config, directory, ids) {
  common <- c("#!/bin/bash -l", "#SBATCH --ntasks=1", "#SBATCH --cpus-per-task=1",
    paste0("#SBATCH --mem=", config$resources$memory_gb, "G"), sprintf("#SBATCH --time=%02d:00:00", config$resources$hours))
  for (name in c("account", "partition")) if (!is.null(config$resources[[name]])) common <- c(common, paste0("#SBATCH --", name, "=", config$resources[[name]]))
  body <- c("set -euo pipefail", paste0("export R_LIBS_USER=", shQuote(paste(.libPaths(), collapse = .Platform$path.sep))),
    "export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1")
  invoke <- paste("/usr/bin/time -v", shQuote(file.path(R.home("bin"), "Rscript")), "--vanilla", shQuote(file.path(directory, "comparison.R")))
  files <- character()
  if (length(ids)) {
    f <- file.path(config$output_dir, "candidates.sbatch")
    writeLines(c(common, sprintf("#SBATCH --array=1-%d%%%d", length(ids), min(length(ids), config$workers)),
      paste0("#SBATCH --output=", shQuote(file.path(config$output_dir, "logs/candidate-%A_%a.log"))),
      body, paste(invoke, "worker", shQuote(config$output_dir), '"$SLURM_ARRAY_TASK_ID"')), f)
    files <- f
  }
  f <- file.path(config$output_dir, "collect.sbatch")
  writeLines(c(common, paste0("#SBATCH --output=", shQuote(file.path(config$output_dir, "logs/collect-%j.log"))),
    body, paste(invoke, "collect", shQuote(config$output_dir))), f)
  c(files, f)
}

comparison_prepare <- function(file, directory, dependencies) {
  config <- comparison_config(file); package <- server_package()
  if (file.exists(config$output_dir)) stop("Use a NEW independent comparison output_dir.")
  reservations <- comparison_rng(config)
  if (!dir.create(config$output_dir)) stop("Cannot create comparison plan directory.")
  for (name in c("logs", "locks", "candidates")) dir.create(file.path(config$output_dir, name))
  started <- proc.time()[["elapsed"]]
  tryCatch({
    spec <- comparison_spec(); cfg <- spec$search_config
    jsonlite::write_json(config, file.path(config$output_dir, "config.frozen.json"), auto_unbox = TRUE, pretty = TRUE, null = "null", digits = NA)
    cat("Preparing complete prespecified comparison: 36 pairs, M121:180, R2000 per scenario.\n")
    preparation <- .aim2_local_candidates(cfg)
    design <- list(manuscript_commit = cfg$manuscript_commit, kappa = .5, rho_min = .1,
      alpha_star = .05, xi = .5, source_model = "six_main_effects", cc_cap_rule = "M", test_only = FALSE)
    scenarios <- list(H0 = tsahec::prepare_simulation_scenario("H0"), H1 = tsahec::prepare_simulation_scenario("H1"))
    comparison_profile(preparation, design, scenarios, spec$budget)
    cmp_kernel(".batch4_rds")(preparation, file.path(config$output_dir, "candidate_preparation.rds"))
    sources <- server_fingerprint(sort(c(cmp_kernel("tsah_source_files")("production"), comparison_files(directory, dependencies))))
    cmp_kernel(".production_require_source_coverage")(sources)
    ids <- preparation$shortlist_ids
    streams <- if (length(ids)) reservations$rng$streams else list()
    schedule <- if (length(ids)) reservations$rng$schedule else data.frame()
    reservoirs <- list()
    if (length(ids)) for (scenario in names(scenarios)) {
      cat("Preparing 2000 baseline-only reservoirs for", scenario, "...\n")
      reservoirs[[scenario]] <- setNames(lapply(seq_len(2000L), function(i) cmp_kernel("make_stage2_reservoir")(
        180L, scenarios[[scenario]], streams[[scenario]][[i]])), as.character(seq_len(2000L)))
    }
    search <- list(schema = "tsahec_comparison_calibration_search_v1", role = spec$role, specification = spec,
      calibration_id = config$calibration_id, mode = "formal_calibration", test_only = FALSE, unit_test = FALSE,
      preparation = preparation, base_design_spec = design, scenarios = scenarios, budget = spec$budget,
      master_seed = config$master_seed, source_fingerprints = sources,
      runtime_environment = cmp_kernel(".batch4_environment")(), rng_schedule = schedule, streams = streams,
      shared_reservoirs = reservoirs, capacity_M = 180L,
      reservations = reservations[setdiff(names(reservations), "rng")])
    search$search_signature <- cmp_kernel(".simulation_signature")(search)
    search$batches <- setNames(lapply(ids, function(id) {
      rule <- preparation$candidates[[id]]$target_rule
      downstream <- design; downstream$planning_config <- rule$config
      namespace <- paste(config$calibration_id, id, sep = "__")
      context <- list(schema = "tsah_production_context_v1", purpose = "calibration", mode = "formal_calibration",
        test_only = FALSE, task_namespace = namespace, calibration_id = config$calibration_id,
        candidate_id = id, search_signature = search$search_signature, target_rule_id = rule$rule_id,
        calibration_role = spec$role, comparison_specification = spec$specification_id,
        budget = spec$budget, source_fingerprints = sources, streams = streams,
        rng_schedule = schedule, shared_reservoirs = reservoirs)
      reps <- paste(namespace, "calibration", c("H0", "H1"), "comparison_calibration", "00001", sep = "__")
      tsahec::prepare_trial_batch(rule, downstream, scenarios, phase = "calibration",
        profiles = data.frame(profile_id = "comparison_calibration", R = 2000L, B = 1000L, B_boot = 1000L),
        master_seed = config$master_seed, representative_tasks = reps, source_files = sources$path, production_context = context)
    }), ids)
    search$integrity_signature <- cmp_kernel(".simulation_signature")(search)
    comparison_validate_search(search)
    cmp_kernel(".batch4_rds")(search, file.path(config$output_dir, "search_spec.rds"))
    for (name in c("candidate_table", "aliases")) cmp_kernel(".batch4_csv")(preparation[[name]], file.path(config$output_dir, paste0(name, ".csv")))
    mappings <- lapply(names(preparation$candidates), function(id) cbind(candidate_id = id, shortlisted = id %in% ids, preparation$candidates[[id]]$target_rule$mapping))
    if (length(mappings)) cmp_kernel(".batch4_csv")(do.call(rbind, mappings), file.path(config$output_dir, "target_mappings.csv"))
    cmp_kernel(".batch4_csv")(data.frame(slot = seq_along(ids), candidate_id = ids), file.path(config$output_dir, "candidate_slots.csv"))
    cmp_kernel(".batch4_csv")(reservations$rng$schedule, file.path(config$output_dir, "rng_schedule.csv"))
    cmp_kernel(".batch4_csv")(reservations$main_reserved_schedule, file.path(config$output_dir, "main_reserved_rng.csv"))
    cmp_kernel(".batch4_csv")(reservations$pilot_reserved_schedule, file.path(config$output_dir, "unexecuted_pilot_reserved_rng.csv"))
    jobs <- comparison_slurm(config, directory, ids)
    immutable <- file.path(config$output_dir, c("config.frozen.json", "candidate_preparation.rds", "search_spec.rds",
      "candidate_table.csv", "aliases.csv", "candidate_slots.csv", "rng_schedule.csv", "main_reserved_rng.csv", "unexecuted_pilot_reserved_rng.csv"))
    if (length(mappings)) immutable <- c(immutable, file.path(config$output_dir, "target_mappings.csv"))
    manifest <- list(schema = "tsahec_comparison_calibration_plan_v1", role = spec$role, specification = spec,
      config = config, budget = spec$budget, package = package, external_sources = server_fingerprint(comparison_files(directory, dependencies)),
      registry = reservations$registry, active_formal_source = reservations$active_formal_source,
      artifacts = server_fingerprint(c(immutable, jobs)), candidate_ids = ids, search_signature = search$search_signature,
      preparation_seconds = proc.time()[["elapsed"]] - started, requested_trials = 4000L * length(ids),
      comparison_trials_executed = 0L, independent_validation_trials = 0L)
    manifest$signature <- cmp_kernel(".simulation_signature")(manifest)
    cmp_kernel(".batch4_rds")(manifest, file.path(config$output_dir, "comparison_manifest.rds"))
    print(manifest[c("requested_trials", "preparation_seconds", "comparison_trials_executed", "independent_validation_trials")])
    cat("PASS: comparison plan prepared; no trial/bootstrap executed.\nPlan directory:", config$output_dir, "\n")
    invisible(manifest)
  }, error = function(e) {
    saveRDS(list(message = conditionMessage(e), config = config, comparison_trials_executed = 0L), file.path(config$output_dir, "preparation_failure.rds"))
    stop(e)
  })
}

comparison_read_manifest <- function(root, directory, dependencies) {
  root <- normalizePath(root, mustWork = TRUE)
  p <- readRDS(file.path(root, "comparison_manifest.rds"))
  if (!identical(p$schema, "tsahec_comparison_calibration_plan_v1") || !identical(p$role, comparison_spec()$role) ||
      !identical(p$specification, comparison_spec()) || !identical(p$budget, comparison_spec()$budget) ||
      !identical(p$signature, cmp_kernel(".simulation_signature")(p[setdiff(names(p), "signature")])) ||
      !identical(p$config$output_dir, root) || !identical(p$package, server_package()) ||
      !identical(p$external_sources, server_fingerprint(comparison_files(directory, dependencies))) ||
      !identical(p$artifacts, server_fingerprint(p$artifacts$path)) ||
      !identical(p$active_formal_source, server_fingerprint(p$config$active_formal_config))) stop("Comparison manifest/source/budget/runtime changed.")
  old <- options(tsahec.rng_registry_root = p$config$prior_rng_dir); on.exit(options(old), add = TRUE)
  if (!identical(p$registry, server_registry(p$config$prior_rng_dir)$fingerprints)) stop("Historical RNG registry changed.")
  p
}

comparison_read <- function(root, directory, dependencies) {
  manifest <- comparison_read_manifest(root, directory, dependencies)
  search <- readRDS(file.path(root, "search_spec.rds")); comparison_validate_search(search)
  if (!identical(search$search_signature, manifest$search_signature) || !identical(names(search$batches), manifest$candidate_ids)) stop("Comparison manifest/search disagree.")
  list(manifest = manifest, search = search, root = manifest$config$output_dir)
}

comparison_status <- function(manifest) {
  rows <- lapply(manifest$candidate_ids, function(id) {
    f <- file.path(manifest$config$output_dir, "candidates", id, "checkpoint.rds")
    r <- if (file.exists(f)) readRDS(f)$records else data.frame(status = character())
    data.frame(candidate_id = id, requested = 4000L, completed = sum(r$status == "completed"),
      failed = sum(r$status == "failed"), validation_trials = 0L)
  })
  if (length(rows)) print(do.call(rbind, rows), row.names = FALSE) else cat("No candidate advanced the reference screen.\n")
}

comparison_execute <- function(batch, path, resume, progress) tsahec::run_trial_batch(batch, path, resume = resume, progress = progress)

comparison_worker <- function(context, slot) {
  slot <- server_count(as.numeric(slot), "slot", length(context$search$batches))
  if (!nzchar(Sys.getenv("SLURM_JOB_ID"))) stop("Use a Slurm compute allocation.")
  if (any(Sys.getenv(c("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS")) != "1")) stop("Use the generated numeric thread environment.")
  actual <- Sys.getenv("SLURM_ARRAY_TASK_ID")
  if (nzchar(actual) && actual != as.character(slot)) stop("Array slot mismatch.")
  id <- names(context$search$batches)[[slot]]; root <- context$root
  lock <- server_lock(root, id); on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (dir.exists(file.path(root, "locks/collection.lock"))) stop("Collection owns this comparison.")
  folder <- file.path(root, "candidates", id)
  comparison_execute(context$search$batches[[id]], folder, dir.exists(folder),
    function(records, task) cat(format(Sys.time(), tz = "UTC"), task$task_id, "completed\n"))
  cat("PASS: comparison candidate completed:", id, "\n")
  invisible(NULL)
}

# Raw checkpoint evidence is re-read, checked against sealed tasks and kernel
# records, then collected without dropping missing/failed requested tasks.
comparison_scan <- function(context) {
  complete <- server_check_records(context$search, context$root)
  records <- hashes <- list()
  for (id in names(context$search$batches)) {
    folder <- file.path(context$root, "candidates", id)
    value <- if (file.exists(file.path(folder, "checkpoint.rds"))) tsahec::read_trial_batch(folder) else NULL
    batch <- context$search$batches[[id]]
    records[[id]] <- if (is.null(value)) cmp_kernel(".batch4_blank_records")(batch) else value$records
    hashes[[id]] <- data.frame(task_id = batch$tasks$task_id,
      checkpoint_md5 = if (is.null(value)) rep(NA_character_, nrow(batch$tasks)) else unname(value$manifest$checkpoint_hashes[batch$tasks$task_id]))
  }
  list(complete = complete, records = if (length(records)) do.call(rbind, records) else data.frame(),
    checkpoint_manifest = if (length(hashes)) do.call(rbind, hashes) else data.frame())
}

comparison_evidence <- function(context, scan) {
  comparison_validate_search(context$search)
  decision <- comparison_recompute(context$search, scan$records, scan$complete)
  e <- list(schema = "tsahec_comparison_calibration_evidence_v1", role = comparison_spec()$role,
    calibration_id = context$search$calibration_id, specification = comparison_spec(),
    search_signature = context$search$search_signature, source_fingerprints = context$search$source_fingerprints,
    status = decision$status, search_complete = decision$search_complete,
    selected_candidate_id = decision$selected_candidate_id, requested_trial_records = scan$records,
    checkpoint_manifest = scan$checkpoint_manifest, decision = decision,
    summary = comparison_summary(context$search, scan$records), test_only = FALSE,
    qualification = "fresh_prespecified_comparison_execution", validation_status = "not_performed")
  e$signature <- cmp_kernel(".simulation_signature")(e)
  e
}

comparison_adapter <- function(evidence, context) {
  if (!is.list(evidence) || !identical(evidence$schema, "tsahec_comparison_calibration_evidence_v1") ||
      !identical(evidence$test_only, FALSE) || !identical(evidence$role, comparison_spec()$role) ||
      !identical(evidence$signature, cmp_kernel(".simulation_signature")(evidence[setdiff(names(evidence), "signature")]))) stop("Comparison evidence identity changed.")
  comparison_validate_search(context$search)
  scan <- comparison_scan(context)
  rebuilt <- comparison_evidence(context, scan)
  if (!identical(evidence, rebuilt)) stop("Comparison records/counts/MC bounds/ranking/winner do not reproduce from checkpoints.")
  list(schema = "tsahec_comparison_adapter_v1", verified = TRUE, status = evidence$status,
    selected_candidate_id = evidence$selected_candidate_id, evidence_signature = evidence$signature,
    frozen_winner = comparison_freeze_winner(context$search, evidence$decision, evidence$signature),
    primary_validation_compatible = FALSE, validation_status = "not_performed")
}

comparison_collect <- function(context) {
  root <- context$root
  lock <- server_lock(root, "collection"); on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (length(setdiff(list.dirs(file.path(root, "locks"), recursive = FALSE), lock))) stop("Candidate locks remain; inspect owners before collection.")
  scan <- comparison_scan(context)
  evidence <- comparison_evidence(context, scan)
  adapter <- comparison_adapter(evidence, context)
  cmp_kernel(".batch4_rds")(evidence, file.path(root, "comparison_evidence.rds"))
  cmp_kernel(".batch4_rds")(adapter, file.path(root, "comparison_adapter.rds"))
  cmp_kernel(".batch4_csv")(scan$records, file.path(root, "trial_records.csv"))
  cmp_kernel(".batch4_csv")(evidence$summary, file.path(root, "comparison_summary.csv"))
  cmp_kernel(".batch4_csv")(evidence$decision$arithmetic$assessment, file.path(root, "candidate_assessments.csv"))
  cmp_kernel(".batch4_csv")(evidence$decision$arithmetic$selection$ranking, file.path(root, "ranking.csv"))
  cmp_kernel(".batch4_json")(list(role = evidence$role, status = evidence$status,
    selected_candidate_id = evidence$selected_candidate_id, adapter_verified = adapter$verified,
    comparison_calibration_trials = if (nrow(scan$records)) sum(scan$records$status == "completed") else 0L,
    independent_validation_trials = 0L, validation_status = "not_performed"), file.path(root, "selection.json"))
  if (!is.null(adapter$frozen_winner)) cmp_kernel(".batch4_rds")(adapter$frozen_winner, file.path(root, "frozen_comparison_winner.rds"))
  print(evidence$summary, row.names = FALSE, digits = 5)
  cat("Comparison calibration status:", evidence$status, "\n")
  invisible(evidence)
}

comparison_unlock <- function(context, name) {
  if (!name %in% c(names(context$search$batches), "collection")) stop("Unknown comparison lock.")
  path <- file.path(context$root, "locks", paste0(name, ".lock"))
  owner <- jsonlite::read_json(file.path(path, "owner.json"), simplifyVector = TRUE)
  if (!is.character(owner$job_id) || !grepl("^[0-9]+$", owner$job_id)) stop("No verifiable Slurm lock owner.")
  queue <- system2("squeue", c("--noheader", "--jobs", owner$job_id), stdout = TRUE, stderr = TRUE)
  if (!is.null(attr(queue, "status")) || any(nzchar(trimws(queue)))) stop("Owner active or scheduler state uncertain.")
  saveRDS(owner, file.path(context$root, "logs", paste0("recovered_", name, "_", owner$job_id, "_", Sys.getpid(), ".rds")))
  unlink(path, recursive = TRUE)
  if (dir.exists(path)) stop("Lock recovery failed.")
}

comparison_main <- function(args, directory) {
  dependencies <- comparison_load(directory)
  if (length(args) < 2L) stop("Use preflight CONFIG, prepare CONFIG, status PLAN, worker PLAN SLOT, collect PLAN or unlock PLAN OWNER.")
  if (args[[1L]] == "preflight" && length(args) == 2L) return(comparison_preflight(args[[2L]]))
  if (args[[1L]] == "prepare" && length(args) == 2L) return(comparison_prepare(args[[2L]], directory, dependencies))
  if (args[[1L]] == "status" && length(args) == 2L) return(comparison_status(comparison_read_manifest(args[[2L]], directory, dependencies)))
  context <- comparison_read(args[[2L]], directory, dependencies)
  if (args[[1L]] == "worker" && length(args) == 3L) return(comparison_worker(context, args[[3L]]))
  if (args[[1L]] == "collect" && length(args) == 2L) return(comparison_collect(context))
  if (args[[1L]] == "unlock" && length(args) == 3L) return(comparison_unlock(context, args[[3L]]))
  stop("Unknown command or argument count.")
}

if (sys.nframe() == 0L) {
  file <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
  args <- commandArgs(trailingOnly = TRUE)
  tryCatch(comparison_main(args, dirname(normalizePath(file, mustWork = TRUE))), error = function(e) {
    if (length(args) >= 2L && dir.exists(file.path(args[[2L]], "logs"))) {
      path <- tempfile("comparison_error_", file.path(args[[2L]], "logs"), ".rds")
      saveRDS(list(command = args, message = conditionMessage(e), job_id = Sys.getenv("SLURM_JOB_ID")), path)
      message("Comparison error snapshot: ", path)
    }
    stop(e)
  })
}
