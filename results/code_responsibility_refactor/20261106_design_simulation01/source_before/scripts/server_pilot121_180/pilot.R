# Package-external, test-only 121:180 / R50 pilot. The accepted tsahec 0.1.0
# kernels, manuscript grid, formal controller and formal evidence stay intact.
# Purpose/input/output: explicit server configuration -> sealed shared-baseline
# pilot batches -> resumable candidate workers -> descriptive pilot tables.

pilot_load <- function(directory) {
  if (!requireNamespace("tsahec", quietly = TRUE)) stop("Install the accepted tsahec 0.1.0 first.")
  paths <- if (dir.exists(file.path(directory, "dependencies"))) {
    file.path(directory, "dependencies", c("calibration.R", "run_simulation_aim2.R", "calibration_controller.R"))
  } else c(file.path(directory, "../server_calibration/calibration.R"),
           file.path(directory, "../package/run_simulation_aim2.R"),
           file.path(directory, "../../development/debug/calibration_controller.R"))
  paths <- normalizePath(paths, mustWork = TRUE)
  scope <- new.env(parent = asNamespace("tsahec"))
  for (path in paths) sys.source(path, envir = scope)
  needed <- c("server_kernel", "server_count", "server_path", "server_config", "server_registry",
    "server_package", "server_fingerprint", "server_lock", "server_check_records",
    ".aim2_local_candidates", "make_calibration_debug_streams")
  for (name in needed) assign(name, get(name, envir = scope), envir = environment(pilot_load))
  paths
}

pilot_spec <- function() {
  server_kernel(".calibration_search_config")(list(n_S = 68L, r_L = 28L, r_U = 45L,
    experimental_prior = c(1, 1), control_prior = c(9, 11), theta_L = .10,
    candidates = 121:180, eta_grid = (90:95) / 100, theta_U_grid = (7:12) / 20,
    p0 = .45, p1 = .60, alpha_star = .05, c0 = .05, c1 = .80,
    reference_c0 = .10, reference_c1 = .80, max_shortlist = 3L,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262", grid_scope = "debug_subgrid"))
}

pilot_config <- function(path) {
  x <- jsonlite::read_json(path, simplifyVector = TRUE)
  required <- c("pilot_id", "master_seed", "output_dir", "prior_rng_dir", "active_formal_config", "workers", "resources")
  if (!is.list(x) || !setequal(names(x), required) || anyDuplicated(names(x))) stop("Use the pilot configuration template.")
  server_kernel(".batch4_string")(x$pilot_id, "pilot_id")
  x$master_seed <- server_count(x$master_seed, "pilot master_seed")
  x$workers <- server_count(x$workers, "workers", 3L)
  x$output_dir <- server_path(x$output_dir, "output_dir", FALSE)
  x$prior_rng_dir <- server_path(x$prior_rng_dir, "prior_rng_dir")
  x$active_formal_config <- server_path(x$active_formal_config, "active_formal_config")
  r <- x$resources
  if (!is.list(r) || !setequal(names(r), c("memory_gb", "hours", "account", "partition"))) stop("Invalid Slurm resources.")
  r$memory_gb <- server_count(r$memory_gb, "memory_gb")
  r$hours <- server_count(r$hours, "hours", 336L)
  for (name in c("account", "partition")) if (!is.null(r[[name]]) &&
      (!is.character(r[[name]]) || length(r[[name]]) != 1L || is.na(r[[name]]) ||
       !grepl("^[A-Za-z0-9_-]+$", r[[name]]))) stop("Invalid Slurm ", name)
  x$resources <- r
  formal <- server_config(x$active_formal_config)
  if (x$master_seed == formal$master_seed || x$output_dir == formal$output_dir ||
      startsWith(paste0(x$output_dir, "/"), paste0(formal$output_dir, "/")) ||
      startsWith(paste0(formal$output_dir, "/"), paste0(x$output_dir, "/")) ||
      startsWith(paste0(x$output_dir, "/"), paste0(x$prior_rng_dir, "/"))) {
    stop("Use a different seed and a disjoint pilot output directory.")
  }
  x
}

# State reservations only: also protect the submitted formal job's 44,000
# states even while its expensive preparation has not written its schedule.
pilot_rng <- function(config) {
  old <- options(tsahec.rng_registry_root = config$prior_rng_dir)
  on.exit(options(old), add = TRUE)
  registry <- server_registry(config$prior_rng_dir)
  prior <- server_kernel(".production_prior_states")(registry$paths)
  formal <- server_config(config$active_formal_config)
  reserved <- server_kernel("make_production_component_streams")(formal$master_seed, 2000L, "calibration", prior)
  rng <- make_calibration_debug_streams(config$master_seed, 50L,
                                        c(prior, reserved$schedule$rng_state))
  list(rng = rng, formal_reservation = reserved$schedule,
       registry = registry$fingerprints, prior_unique_states = length(prior),
       active_formal_source = server_fingerprint(config$active_formal_config))
}

pilot_preflight <- function(config_file) {
  package <- server_package()
  config <- pilot_config(config_file)
  check <- pilot_rng(config)
  print(list(mode = "exploratory_pilot", test_only = TRUE, package = package,
    search = pilot_spec(), budget = list(R = 50L, B = 1000L, B_boot = 1000L),
    validation_R = 0L, config = config, prior_unique_states = check$prior_unique_states,
    active_formal_reserved_states = nrow(check$formal_reservation),
    new_pilot_states = nrow(check$rng$schedule), trials_executed = 0L))
  invisible(check)
}

pilot_files <- function(directory, dependencies) {
  normalizePath(c(file.path(directory, c("pilot.R", "submit_pilot.sh")), dependencies), mustWork = TRUE)
}

# The job scripts use one writer per complete candidate (H0 and H1 together).
# Collection is scheduled after every array element has terminated.
pilot_slurm <- function(config, directory, count) {
  common <- c("#!/bin/bash -l", "#SBATCH --ntasks=1", "#SBATCH --cpus-per-task=1",
    paste0("#SBATCH --mem=", config$resources$memory_gb, "G"),
    sprintf("#SBATCH --time=%02d:00:00", config$resources$hours))
  for (name in c("account", "partition")) if (!is.null(config$resources[[name]])) {
    common <- c(common, paste0("#SBATCH --", name, "=", config$resources[[name]]))
  }
  body <- c("set -euo pipefail", paste0("export R_LIBS_USER=", shQuote(paste(.libPaths(), collapse = .Platform$path.sep))),
    "export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1")
  command <- paste("/usr/bin/time -v", shQuote(file.path(R.home("bin"), "Rscript")),
    "--vanilla", shQuote(file.path(directory, "pilot.R")))
  files <- character()
  if (count) {
    file <- file.path(config$output_dir, "candidates.sbatch")
    writeLines(c(common, sprintf("#SBATCH --array=1-%d%%%d", count, min(count, config$workers)),
      paste0("#SBATCH --output=", shQuote(file.path(config$output_dir, "logs/candidate-%A_%a.log"))),
      body, paste(command, "worker", shQuote(config$output_dir), '"$SLURM_ARRAY_TASK_ID"')), file)
    files <- file
  }
  file <- file.path(config$output_dir, "collect.sbatch")
  writeLines(c(common, paste0("#SBATCH --output=", shQuote(file.path(config$output_dir, "logs/collect-%j.log"))),
    body, paste(command, "collect", shQuote(config$output_dir))), file)
  c(files, file)
}

pilot_prepare <- function(config_file, directory, dependencies) {
  package <- server_package()
  config <- pilot_config(config_file)
  if (file.exists(config$output_dir)) stop("Preparation needs a NEW pilot output_dir.")
  check <- pilot_rng(config)
  if (!dir.create(config$output_dir)) stop("Cannot create pilot output directory.")
  for (name in c("logs", "locks", "candidates")) dir.create(file.path(config$output_dir, name))
  started <- proc.time()[["elapsed"]]
  tryCatch({
    cfg <- pilot_spec()
    cat("Building the independent 36-pair, M=121:180 pilot shortlist...\n")
    preparation <- .aim2_local_candidates(cfg)
    server_kernel("validate_calibration_preparation")(preparation)
    ids <- preparation$shortlist_ids
    scenarios <- lapply(c("H0", "H1"), function(id) tsahec::prepare_simulation_scenario(
      id, n_H = 230L, lambda = .50, p0 = .45, p1 = .60))
    names(scenarios) <- c("H0", "H1")
    reservoirs <- lapply(names(scenarios), function(id) {
      setNames(lapply(seq_len(50L), function(i) server_kernel("make_stage2_reservoir")(
        180L, scenarios[[id]], check$rng$streams[[id]][[i]])), as.character(seq_len(50L)))
    })
    names(reservoirs) <- names(scenarios)
    design <- list(manuscript_commit = cfg$manuscript_commit, kappa = .50, rho_min = .10,
      alpha_star = .05, xi = .50, source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
    sources <- server_fingerprint(sort(c(server_kernel("tsah_source_files")("simulation"),
                                         pilot_files(directory, dependencies))))
    identity <- list(schema = "tsahec_external_121_180_pilot_v1", config = config,
      preparation = preparation, budget = list(R = 50L, B = 1000L, B_boot = 1000L),
      rng_schedule = check$rng$schedule, runtime = package, source_fingerprints = sources,
      registry = check$registry, active_formal_source = check$active_formal_source,
      formal_reservation = check$formal_reservation,
      mode = "exploratory_pilot", test_only = TRUE, validation_status = "not_performed")
    identity$search_signature <- server_kernel(".simulation_signature")(identity)
    batches <- setNames(lapply(ids, function(id) {
      rule <- preparation$candidates[[id]]$target_rule
      spec <- design; spec$planning_config <- rule$config
      namespace <- paste(config$pilot_id, id, sep = "__")
      context <- list(schema = "tsah_calibration_context_v1", task_namespace = namespace,
        candidate_id = id, search_signature = identity$search_signature,
        streams = check$rng$streams, rng_schedule = check$rng$schedule, shared_reservoirs = reservoirs)
      reps <- paste(namespace, "calibration_debug", c("H0", "H1"), "pilot_R50_B1000", "00001", sep = "__")
      tsahec::prepare_trial_batch(rule, spec, scenarios, "calibration_debug",
        data.frame(profile_id = "pilot_R50_B1000", R = 50L, B = 1000L, B_boot = 1000L),
        config$master_seed, representative_tasks = reps, source_files = sources$path,
        calibration_context = context)
    }), ids)
    scripts <- pilot_slurm(config, directory, length(ids))
    plan <- c(identity, list(batches = batches, job_scripts = server_fingerprint(scripts),
                            preparation_seconds = proc.time()[["elapsed"]] - started))
    plan$signature <- server_kernel(".simulation_signature")(plan)
    saveRDS(plan, file.path(config$output_dir, "pilot_plan.rds"), version = 3L)
    server_kernel(".batch4_csv")(preparation$candidate_table, file.path(config$output_dir, "candidate_table.csv"))
    server_kernel(".batch4_csv")(preparation$aliases, file.path(config$output_dir, "candidate_aliases.csv"))
    server_kernel(".batch4_csv")(check$rng$schedule, file.path(config$output_dir, "rng_schedule.csv"))
    server_kernel(".batch4_csv")(check$formal_reservation, file.path(config$output_dir, "active_formal_reserved_rng.csv"))
    mappings <- lapply(ids, function(id) cbind(candidate_id = id, preparation$candidates[[id]]$target_rule$mapping))
    if (length(mappings)) server_kernel(".batch4_csv")(do.call(rbind, mappings), file.path(config$output_dir, "shortlist_mappings.csv"))
    slots <- data.frame(slot = seq_along(ids), candidate_id = ids)
    server_kernel(".batch4_csv")(slots, file.path(config$output_dir, "candidate_slots.csv"))
    jsonlite::write_json(config, file.path(config$output_dir, "config.frozen.json"),
      auto_unbox = TRUE, pretty = TRUE, null = "null", digits = NA)
    print(data.frame(parameter_pairs = preparation$threshold_pair_count,
      shortlisted = length(ids), requested_pilot_trials = length(ids) * 100L,
      formal_calibration_trials = 0L, validation_trials = 0L))
    cat("PASS: independent pilot prepared; zero trial executions.\nPilot directory:", config$output_dir, "\n")
    invisible(plan)
  }, error = function(e) {
    saveRDS(list(message = conditionMessage(e), config = config, trials_executed = 0L),
            file.path(config$output_dir, "preparation_failure.rds"))
    stop(e)
  })
}

pilot_read <- function(root, directory, dependencies) {
  root <- normalizePath(root, mustWork = TRUE)
  plan <- readRDS(file.path(root, "pilot_plan.rds"))
  if (!identical(plan$schema, "tsahec_external_121_180_pilot_v1") ||
      !identical(plan$test_only, TRUE) || !identical(plan$mode, "exploratory_pilot") ||
      !identical(plan$config$output_dir, root) || !identical(plan$signature,
        server_kernel(".simulation_signature")(plan[setdiff(names(plan), "signature")]))) stop("Pilot plan integrity changed.")
  server_kernel("validate_calibration_preparation")(plan$preparation)
  if (!identical(plan$preparation$config, pilot_spec()) ||
      !identical(plan$budget, list(R = 50L, B = 1000L, B_boot = 1000L)) ||
      !identical(plan$runtime, server_package()) ||
      !identical(plan$source_fingerprints, server_fingerprint(sort(c(
        server_kernel("tsah_source_files")("simulation"), pilot_files(directory, dependencies))))) ||
      !identical(plan$job_scripts, server_fingerprint(plan$job_scripts$path)) ||
      !identical(plan$active_formal_source, server_fingerprint(plan$config$active_formal_config))) {
    stop("Pilot configuration, code, package, runtime or active formal reservation changed.")
  }
  old <- options(tsahec.rng_registry_root = plan$config$prior_rng_dir)
  on.exit(options(old), add = TRUE)
  if (!identical(plan$registry, server_registry(plan$config$prior_rng_dir)$fingerprints)) stop("Prior RNG registry changed.")
  for (batch in plan$batches) server_kernel(".batch4_validate")(batch)
  plan
}

pilot_status <- function(plan) {
  rows <- lapply(names(plan$batches), function(id) {
    folder <- file.path(plan$config$output_dir, "candidates", id)
    file <- file.path(folder, "checkpoint.rds")
    records <- if (file.exists(file)) tsahec::read_trial_batch(folder)$records else server_kernel(".batch4_blank_records")(plan$batches[[id]])
    data.frame(candidate_id = id, requested = nrow(records), completed = sum(records$status == "completed"),
      failed = sum(records$status == "failed"), test_only = TRUE, validation_status = "not_performed")
  })
  if (length(rows)) print(do.call(rbind, rows), row.names = FALSE) else cat("No candidate advanced the reference screen.\n")
}

pilot_execute_batch <- function(batch, folder, resume, progress) {
  tsahec::run_trial_batch(batch, folder, resume = resume, progress = progress)
}

pilot_worker <- function(plan, slot) {
  slot <- server_count(as.numeric(slot), "slot", length(plan$batches))
  if (!nzchar(Sys.getenv("SLURM_JOB_ID"))) stop("Run candidate workers in a Slurm allocation.")
  if (any(Sys.getenv(c("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS")) != "1")) stop("Use the generated single-thread worker scripts.")
  array_slot <- Sys.getenv("SLURM_ARRAY_TASK_ID")
  if (nzchar(array_slot) && array_slot != as.character(slot)) stop("Array slot mismatch.")
  root <- plan$config$output_dir
  id <- names(plan$batches)[[slot]]
  lock <- server_lock(root, id); on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (dir.exists(file.path(root, "locks/collection.lock"))) stop("Collection owns this pilot.")
  folder <- file.path(root, "candidates", id)
  start <- proc.time()[["elapsed"]]
  result <- pilot_execute_batch(plan$batches[[id]], folder, resume = dir.exists(folder),
    progress = function(records, task) cat(format(Sys.time(), tz = "UTC"), task$task_id, "completed\n"))
  cat("PASS: pilot candidate", id, "completed in", proc.time()[["elapsed"]] - start, "seconds.\n")
  invisible(result)
}

# Summaries retain requested denominators and unknown decisions; they do not
# create a formal producer artifact, a frozen winner or a validation bundle.
pilot_report <- function(records, preparation) {
  s <- tsahec::summarize_trial_records(records)$groups
  rows <- lapply(seq_len(nrow(s)), function(i) {
    group <- s[i, , drop = FALSE]
    id <- group$rule_id
    candidate <- preparation$candidates[[id]]
    if (is.null(candidate)) stop("Unknown pilot rule in collected records.")
    bound <- server_kernel("cp_program_bounds")(group$positive_count, group$decisions_unknown, group$R_requested)
    rule <- candidate$target_rule
    data.frame(candidate_id = id, eta = candidate$eta, theta_U = candidate$theta_U,
      M_at_x41 = rule$mapping$M[match(41L, rule$mapping$x)], scenario = group$scenario_id,
      R = group$R_requested, completed = group$R_completed, stage2_started = group$R_stage2_entered,
      early_positive = group$stage1_positive_count, ate_positive = group$stage2_positive_count,
      early_contribution = group$stage1_positive_probability, ate_contribution = group$stage2_positive_probability,
      total_positive = group$positive_count, unresolved = group$decisions_unknown,
      pi_plus = bound$point, mcse = group$positive_mcse, mc_lower = bound$L, mc_upper = bound$U,
      mean_new_enrollment = group$expected_total_enrollment,
      point_target_met = if (is.na(bound$point)) NA else if (group$scenario_id == "H0") bound$point <= .05 else bound$point >= .80,
      conservative_bound_target_met = if (group$scenario_id == "H0") bound$U <= .05 else bound$L >= .80,
      test_only = TRUE, calibration_status = "not_calibrated", validation_status = "not_performed")
  })
  do.call(rbind, rows)
}

pilot_collect <- function(plan) {
  root <- plan$config$output_dir
  lock <- server_lock(root, "collection"); on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (length(setdiff(list.dirs(file.path(root, "locks"), recursive = FALSE), lock))) stop("Candidate locks remain; wait for workers or inspect stopped jobs.")
  complete <- server_check_records(plan, root)
  records <- lapply(names(plan$batches), function(id) {
    path <- file.path(root, "candidates", id)
    if (file.exists(file.path(path, "checkpoint.rds"))) tsahec::read_trial_batch(path)$records else server_kernel(".batch4_blank_records")(plan$batches[[id]])
  })
  if (length(records)) {
    records <- do.call(rbind, records)
    table <- pilot_report(records, plan$preparation)
    server_kernel(".batch4_csv")(records, file.path(root, "pilot_trial_records.csv"))
    server_kernel(".batch4_csv")(table, file.path(root, "pilot_candidate_summary.csv"))
    print(table, row.names = FALSE, digits = 5)
  }
  status <- list(status = if (!length(plan$batches)) "no_reference_shortlist" else if (complete) "pilot_completed" else "incomplete_execution",
    test_only = TRUE, selected_candidate_id = NULL, calibration_status = "not_calibrated",
    validation_status = "not_performed", formal_calibration_trials = 0L, validation_trials = 0L)
  jsonlite::write_json(status, file.path(root, "pilot_status.json"), auto_unbox = TRUE, pretty = TRUE, null = "null")
  cat("Pilot collection status:", status$status, "\n")
  invisible(status)
}

pilot_unlock <- function(plan, name) {
  if (!name %in% c(names(plan$batches), "collection")) stop("Unknown pilot lock owner.")
  root <- plan$config$output_dir
  path <- file.path(root, "locks", paste0(name, ".lock"))
  owner <- jsonlite::read_json(file.path(path, "owner.json"), simplifyVector = TRUE)
  if (!is.character(owner$job_id) || !grepl("^[0-9]+$", owner$job_id)) stop("Lock has no verifiable Slurm owner.")
  queue <- system2("squeue", c("--noheader", "--jobs", owner$job_id), stdout = TRUE, stderr = TRUE)
  if (!is.null(attr(queue, "status")) || any(nzchar(trimws(queue)))) stop("Owner still active or scheduler state could not be verified.")
  saveRDS(owner, file.path(root, "logs", paste0("recovered_", name, "_", owner$job_id, "_", Sys.getpid(), ".rds")))
  unlink(path, recursive = TRUE)
  if (dir.exists(path)) stop("Lock recovery failed.")
  cat("Recovered stopped pilot owner:", name, owner$job_id, "\n")
}

pilot_main <- function(args, directory) {
  dependencies <- pilot_load(directory)
  if (length(args) < 2L) stop("Use preflight CONFIG, prepare CONFIG, worker PLAN SLOT, status PLAN, or collect PLAN.")
  if (args[[1L]] == "preflight" && length(args) == 2L) return(pilot_preflight(args[[2L]]))
  if (args[[1L]] == "prepare" && length(args) == 2L) return(pilot_prepare(args[[2L]], directory, dependencies))
  plan <- pilot_read(args[[2L]], directory, dependencies)
  if (args[[1L]] == "worker" && length(args) == 3L) return(pilot_worker(plan, args[[3L]]))
  if (args[[1L]] == "status" && length(args) == 2L) return(pilot_status(plan))
  if (args[[1L]] == "collect" && length(args) == 2L) return(pilot_collect(plan))
  if (args[[1L]] == "unlock" && length(args) == 3L) return(pilot_unlock(plan, args[[3L]]))
  stop("Unknown command or incorrect argument count.")
}

if (sys.nframe() == 0L) {
  file <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
  args <- commandArgs(trailingOnly = TRUE)
  tryCatch(pilot_main(args, dirname(normalizePath(file, mustWork = TRUE))), error = function(e) {
    if (length(args) >= 2L && dir.exists(file.path(args[[2L]], "logs"))) {
      path <- tempfile("pilot_error_", file.path(args[[2L]], "logs"), ".rds")
      saveRDS(list(command = args, message = conditionMessage(e), job_id = Sys.getenv("SLURM_JOB_ID")), path)
      message("Pilot failure snapshot: ", path)
    }
    stop(e)
  })
}
