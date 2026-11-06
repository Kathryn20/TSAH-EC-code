# External deployment controller for the unchanged installed tsahec 0.1.0.
# Candidate workers call run_trial_batch(). Collection reuses the package's
# producer and adapter. No command invokes independent validation.

server_kernel <- function(name) getFromNamespace(name, "tsahec")

server_package <- function() {
  if (!requireNamespace("tsahec", quietly = TRUE) ||
      as.character(utils::packageVersion("tsahec")) != "0.1.0") {
    stop("Load the accepted tsahec 0.1.0 installation.", call. = FALSE)
  }
  list(runtime = server_kernel(".batch4_environment")(),
       provenance = server_kernel(".tsahec_package_provenance")(),
       dependency_versions = vapply(c("checkmate", "ROI", "ROI.plugin.lpsolve", "lpSolveAPI"),
         function(p) as.character(utils::packageVersion(p)), character(1)))
}

server_files <- function(directory) {
  normalizePath(file.path(directory, c("calibration.R", "submit_calibration.sh")),
                mustWork = TRUE)
}

server_fingerprint <- function(paths) {
  server_kernel("trial_batch_source_fingerprints")(paths)
}

server_count <- function(x, name, maximum = .Machine$integer.max) {
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x) ||
      x < 1 || x != floor(x) || x > maximum) stop("Invalid ", name, call. = FALSE)
  as.integer(x)
}

server_path <- function(x, name, existing = TRUE) {
  if (!is.character(x) || length(x) != 1L || is.na(x) ||
      !startsWith(x, "/") || grepl("[\r\n]", x)) {
    stop(name, " must be an absolute path without line breaks.", call. = FALSE)
  }
  if (existing) normalizePath(x, mustWork = TRUE) else {
    file.path(normalizePath(dirname(x), mustWork = TRUE), basename(x))
  }
}

server_config <- function(path) {
  x <- jsonlite::read_json(path, simplifyVector = TRUE)
  required <- c("calibration_id", "master_seed", "output_dir", "prior_rng_dir",
                "workers", "resources")
  if (!is.list(x) || anyDuplicated(names(x)) || !all(required %in% names(x)) ||
      any(!names(x) %in% c(required, "preparation_file"))) {
    stop("Supply the documented calibration configuration.", call. = FALSE)
  }
  server_kernel(".batch4_string")(x$calibration_id, "calibration_id")
  x$master_seed <- server_count(x$master_seed, "explicit master_seed")
  x$workers <- server_count(x$workers, "workers", 3L)
  x$output_dir <- server_path(x$output_dir, "output_dir", FALSE)
  server_path(dirname(x$output_dir), "output parent")
  x$prior_rng_dir <- server_path(x$prior_rng_dir, "prior_rng_dir")
  if (!is.null(x$preparation_file)) {
    x$preparation_file <- server_path(x$preparation_file, "preparation_file")
  }
  resources <- x$resources
  if (!is.list(resources) || anyDuplicated(names(resources)) || !setequal(names(resources),
      c("memory_gb", "hours", "account", "partition"))) stop("Invalid resources.")
  resources$memory_gb <- server_count(resources$memory_gb, "memory_gb")
  resources$hours <- server_count(resources$hours, "hours", 336L)
  for (name in c("account", "partition")) {
    value <- resources[[name]]
    if (!is.null(value) && (!is.character(value) || length(value) != 1L ||
        is.na(value) || !grepl("^[A-Za-z0-9_-]+$", value))) {
      stop("Invalid Slurm ", name, call. = FALSE)
    }
  }
  x$resources <- resources
  x
}

server_search_config <- function() {
  reference <- server_kernel("design_reference_parameters")()
  server_kernel(".calibration_search_config")(list(
    n_S = reference$n_S, r_L = reference$r_L, r_U = reference$r_U,
    experimental_prior = reference$experimental_prior,
    control_prior = reference$control_prior, theta_L = reference$theta_L,
    eta_grid = reference$eta_range, theta_U_grid = reference$theta_U_range,
    candidates = reference$candidates, p0 = .45, p1 = .60,
    alpha_star = .05, c0 = .05, c1 = .80,
    reference_c0 = .10, reference_c1 = .80, max_shortlist = 3L,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    grid_scope = "manuscript_grid"
  ))
}

# Registry paths are relative so a byte-verified registry can be transferred.
# Original source paths and hashes remain in its provenance record.
server_registry <- function(root) {
  provenance <- file.path(root, "registry_provenance.rds")
  table_path <- file.path(root, "registry_sources.csv")
  if (!all(file.exists(c(provenance, table_path)))) stop("Build a complete RNG registry first.")
  saved <- readRDS(provenance)
  rows <- saved$sources
  if (!identical(saved$purpose, "historical_rng_registry") || !is.data.frame(rows) ||
      !nrow(rows) || anyDuplicated(rows$registry_path) ||
      any(!grepl("^source_[0-9]+/rng_schedule\\.csv$", rows$registry_path))) {
    stop("Malformed historical RNG registry provenance.")
  }
  paths <- normalizePath(file.path(root, rows$registry_path), mustWork = TRUE)
  found <- server_kernel(".production_prior_rng_paths")()
  if (!setequal(found, paths) ||
      !identical(unname(tools::md5sum(paths)), rows$registry_md5)) {
    stop("RNG registry has missing, extra or changed schedules.")
  }
  table <- utils::read.csv(table_path, stringsAsFactors = FALSE)
  if (!isTRUE(all.equal(table, rows, check.attributes = FALSE, tolerance = 0))) {
    stop("RNG source table and provenance disagree.")
  }
  list(paths = sort(paths), fingerprints = server_fingerprint(c(paths, provenance, table_path)))
}

# Explicit preflight checks the seed schedule without generating patients.
server_preflight <- function(config_file) {
  package <- server_package()
  config <- server_config(config_file)
  old <- options(tsahec.rng_registry_root = config$prior_rng_dir)
  on.exit(options(old), add = TRUE)
  paths <- server_registry(config$prior_rng_dir)$paths
  prior <- server_kernel(".production_prior_states")(paths)
  states <- server_kernel("make_production_component_streams")(
    config$master_seed, 2000L, "calibration", prior)
  print(list(package = package, config = config, search = server_search_config(),
    prior_schedule_files = length(paths), prior_unique_states = length(prior),
    calibration_component_states = nrow(states$schedule),
    calibration_trial_executions = 0L, independent_validation_executions = 0L))
  invisible(config)
}

server_assert_formal <- function(search) {
  if (!identical(search$mode, "formal_calibration") ||
      !identical(search$test_only, FALSE) || !identical(search$unit_test, FALSE)) {
    stop("The external controller requires genuine formal search provenance.")
  }
  server_kernel(".validate_production_calibration_search")(search)
  invisible(TRUE)
}

server_slurm <- function(config, directory, rscript, library, ids) {
  common <- c("#!/bin/bash -l", "#SBATCH --ntasks=1", "#SBATCH --cpus-per-task=1",
    paste0("#SBATCH --mem=", config$resources$memory_gb, "G"),
    sprintf("#SBATCH --time=%02d:00:00", config$resources$hours))
  for (name in c("account", "partition")) {
    value <- config$resources[[name]]
    if (!is.null(value)) common <- c(common, paste0("#SBATCH --", name, "=", value))
  }
  execution <- c("set -euo pipefail", paste0("export R_LIBS_USER=", shQuote(library)),
    "export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1")
  invoke <- paste(shQuote(rscript), "--vanilla", shQuote(file.path(directory, "calibration.R")))
  files <- character()
  if (length(ids)) {
    lines <- c(common,
      sprintf("#SBATCH --array=1-%d%%%d", length(ids), min(config$workers, length(ids))),
      paste0("#SBATCH --output=", shQuote(file.path(config$output_dir, "logs/candidate-%A_%a.log"))),
      execution, paste("exec", invoke, "worker", shQuote(config$output_dir),
                       '"$SLURM_ARRAY_TASK_ID"'))
    path <- file.path(config$output_dir, "candidates.sbatch")
    writeLines(lines, path)
    files <- c(files, path)
  }
  path <- file.path(config$output_dir, "collect.sbatch")
  writeLines(c(common,
    paste0("#SBATCH --output=", shQuote(file.path(config$output_dir, "logs/collect-%j.log"))), execution,
    paste("exec", invoke, "collect", shQuote(config$output_dir))), path)
  c(files, path)
}

# Preparation uses the package's complete frozen grid. It generates baseline
# reservoirs, but executes zero complete trials and zero bootstrap draws.
server_prepare <- function(config_file, directory) {
  package <- server_package()
  config <- server_config(config_file)
  if (file.exists(config$output_dir)) stop("Use a new output_dir for preparation.")
  sources <- server_fingerprint(server_files(directory))
  old <- options(tsahec.rng_registry_root = config$prior_rng_dir)
  on.exit(options(old), add = TRUE)
  registry <- server_registry(config$prior_rng_dir)
  prior <- registry$paths
  search_config <- server_search_config()
  if (!dir.create(config$output_dir)) stop("Cannot create the new plan directory.")
  for (name in c("logs", "locks", "candidates")) dir.create(file.path(config$output_dir, name))
  tryCatch({
    jsonlite::write_json(config, file.path(config$output_dir, "config.frozen.json"),
                         pretty = TRUE, auto_unbox = TRUE, null = "null", digits = NA)
    cat("Preparing the complete frozen candidate search.\n")
    preparation <- if (is.null(config$preparation_file)) {
      tsahec::prepare_calibration_candidates(search_config)
    } else readRDS(config$preparation_file)
    if (!identical(preparation$config, search_config)) stop("Preparation configuration differs.")
    budget <- list(R = 2000L, B = 1000L, B_boot = 1000L)
    server_kernel(".production_calibration_profile")(preparation, budget, "formal_calibration")
    saveRDS(preparation, file.path(config$output_dir, "candidate_preparation.rds"), version = 3L)
    design <- list(manuscript_commit = search_config$manuscript_commit,
      kappa = .5, rho_min = .1, alpha_star = .05, xi = .5,
      source_model = "six_main_effects", cc_cap_rule = "M", test_only = FALSE)
    scenarios <- list(H0 = tsahec::prepare_simulation_scenario("H0"),
                      H1 = tsahec::prepare_simulation_scenario("H1"))
    cat("Preparing shared baseline reservoirs and sealed production batches.\n")
    search <- tsahec::prepare_hybrid_calibration(preparation, design, scenarios, budget,
      config$master_seed, config$calibration_id, "formal_calibration",
      source_files = sort(c(server_kernel("tsah_source_files")("production"), sources$path)),
      prior_rng_schedule_files = prior)
    server_assert_formal(search)
    saveRDS(search, file.path(config$output_dir, "search_spec.rds"), version = 3L)
    ids <- names(search$batches)
    utils::write.csv(data.frame(slot = seq_along(ids), candidate_id = ids),
      file.path(config$output_dir, "candidate_slots.csv"), row.names = FALSE)
    for (name in c("candidate_table", "aliases")) {
      utils::write.csv(preparation[[name]],
        file.path(config$output_dir, paste0(name, ".csv")), row.names = FALSE)
    }
    mappings <- lapply(names(preparation$candidates), function(id) {
      cbind(candidate_id = id, shortlisted = id %in% ids,
            preparation$candidates[[id]]$target_rule$mapping)
    })
    utils::write.csv(do.call(rbind, mappings), file.path(config$output_dir, "target_mappings.csv"), row.names = FALSE)
    utils::write.csv(search$rng_schedule, file.path(config$output_dir, "rng_schedule.csv"), row.names = FALSE)
    rscript <- normalizePath(file.path(R.home("bin"), "Rscript"), mustWork = TRUE)
    library <- dirname(find.package("tsahec"))
    jobs <- server_slurm(config, directory, rscript, library, ids)
    immutable <- file.path(config$output_dir, c("config.frozen.json", "candidate_preparation.rds",
      "search_spec.rds", "candidate_slots.csv", "candidate_table.csv", "aliases.csv", "rng_schedule.csv", "target_mappings.csv"))
    manifest <- list(schema = "tsahec_external_calibration_plan_v1", mode = "formal_calibration",
      budget = budget, config = config,
      package = package, external_sources = sources, registry = registry$fingerprints,
      artifacts = server_fingerprint(c(immutable, jobs)), candidate_ids = ids,
      search_signature = search$search_signature, rscript = rscript, library = library,
      candidate_jobs = length(ids), requested_trials = sum(vapply(search$batches,
        function(b) nrow(b$tasks), integer(1))), formal_trials_executed = 0L,
      formal_validation_trials_executed = 0L, stop_after = "calibration_handoff")
    manifest$signature <- server_kernel(".simulation_signature")(manifest)
    saveRDS(manifest, file.path(config$output_dir, "deployment_manifest.rds"), version = 3L)
    print(manifest[c("candidate_jobs", "requested_trials", "formal_trials_executed", "stop_after")])
    cat("Plan prepared at", config$output_dir, "\n")
    invisible(manifest)
  }, error = function(e) {
    saveRDS(list(message = conditionMessage(e), config = config, formal_trials_executed = 0L),
      file.path(config$output_dir, "preparation_failure.rds"))
    stop(e)
  })
}

server_read_manifest <- function(root, directory) {
  package <- server_package()
  root <- normalizePath(root, mustWork = TRUE)
  plan <- readRDS(file.path(root, "deployment_manifest.rds"))
  if (!identical(plan$schema, "tsahec_external_calibration_plan_v1") ||
      !identical(plan$mode, "formal_calibration") ||
      !identical(plan$signature, server_kernel(".simulation_signature")(
        plan[setdiff(names(plan), "signature")])) ||
      !identical(root, plan$config$output_dir) || !identical(package, plan$package)) {
    stop("Plan identity or installed package/runtime changed.")
  }
  server_kernel(".production_budget")(plan$budget, formal = TRUE, purpose = "calibration")
  if (!identical(plan$external_sources, server_fingerprint(server_files(directory))) ||
      !identical(plan$artifacts, server_fingerprint(plan$artifacts$path))) {
    stop("Deployment code or frozen plan artifacts changed.")
  }
  options(tsahec.rng_registry_root = plan$config$prior_rng_dir)
  registry <- server_registry(plan$config$prior_rng_dir)
  if (!identical(plan$registry, registry$fingerprints)) stop("Prior RNG registry changed.")
  plan
}

server_read_plan <- function(root, directory) {
  plan <- server_read_manifest(root, directory)
  root <- normalizePath(root, mustWork = TRUE)
  search <- readRDS(file.path(root, "search_spec.rds"))
  server_assert_formal(search)
  if (!identical(search$search_signature, plan$search_signature) ||
      !identical(names(search$batches), plan$candidate_ids)) stop("Search differs from plan.")
  list(manifest = plan, search = search, root = root)
}

server_lock <- function(root, name) {
  path <- file.path(root, "locks", paste0(name, ".lock"))
  if (!dir.create(path, showWarnings = FALSE)) {
    stop("Another operation owns this lock. Inspect job state before recovery: ", path)
  }
  tryCatch(jsonlite::write_json(list(pid = Sys.getpid(), host = Sys.info()[["nodename"]],
    job_id = Sys.getenv("SLURM_JOB_ID"), array_job_id = Sys.getenv("SLURM_ARRAY_JOB_ID"),
    array_task_id = Sys.getenv("SLURM_ARRAY_TASK_ID")), file.path(path, "owner.json"),
    auto_unbox = TRUE, pretty = TRUE), error = function(e) {
      unlink(path, recursive = TRUE)
      stop(e)
    })
  path
}

server_worker <- function(root, slot, directory) {
  slot <- server_count(as.numeric(slot), "candidate slot")
  if (!nzchar(Sys.getenv("SLURM_JOB_ID"))) stop("Candidate workers require a Slurm allocation.")
  context <- server_read_plan(root, directory)
  threads <- Sys.getenv(c("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"))
  if (any(threads != "1")) stop("Use the frozen single-thread numeric environment from candidates.sbatch.")
  if (slot > length(context$manifest$candidate_ids)) stop("Unknown candidate slot.")
  array_slot <- Sys.getenv("SLURM_ARRAY_TASK_ID")
  if (nzchar(array_slot) && as.integer(array_slot) != slot) stop("Slurm array slot differs.")
  id <- context$manifest$candidate_ids[[slot]]
  lock <- server_lock(context$root, id)
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (dir.exists(file.path(root, "locks", "collection.lock"))) stop("Collection owns this run.")
  job_record <- list(candidate_id = id, slot = slot, pid = Sys.getpid(),
    host = Sys.info()[["nodename"]], job_id = Sys.getenv("SLURM_JOB_ID"),
    array_job_id = Sys.getenv("SLURM_ARRAY_JOB_ID"),
    array_task_id = Sys.getenv("SLURM_ARRAY_TASK_ID"),
    cpus = Sys.getenv("SLURM_CPUS_PER_TASK"), memory_mb = Sys.getenv("SLURM_MEM_PER_NODE"),
    search_signature = context$search$search_signature)
  saveRDS(job_record, file.path(root, "logs", paste0(id, "_job_",
    Sys.getenv("SLURM_JOB_ID"), "_pid_", Sys.getpid(), ".rds")))
  path <- file.path(root, "candidates", id)
  result <- server_kernel("run_trial_batch")(context$search$batches[[id]], path,
    resume = dir.exists(path), progress = function(records, task) {
      cat(id, sum(records$status == "completed"), "/", nrow(records), task$task_id, "\n")
      flush.console()
    })
  cat("Candidate completed", id, "\n")
  invisible(result)
}

# Collection checks actual durable trial files before using the existing
# evidence producer. Missing candidates remain requested but not completed.
server_check_records <- function(search, root) {
  complete <- TRUE
  for (id in names(search$batches)) {
    folder <- file.path(root, "candidates", id)
    if (!file.exists(file.path(folder, "checkpoint.rds"))) { complete <- FALSE; next }
    result <- tsahec::read_trial_batch(folder)
    batch <- search$batches[[id]]
    if (!identical(result$batch, batch) ||
        !identical(result$records$task_id, batch$tasks$task_id) ||
        any(!result$records$status %in% c("completed", "failed", "not_started"))) {
      stop("Candidate records differ from the frozen task list.")
    }
    complete <- complete && all(result$records$status == "completed")
    context_signature <- if (is.null(batch$production_context)) NULL else {
      server_kernel(".simulation_signature")(batch$production_context)
    }
    for (i in which(result$records$status == "completed")) {
      task <- result$records$task_id[[i]]
      path <- file.path(folder, "trials", paste0(task, ".rds"))
      if (!file.exists(path) || !identical(unname(tools::md5sum(path)),
          result$manifest$checkpoint_hashes[[task]])) stop("Missing or changed trial checkpoint: ", task)
      saved <- readRDS(path)
      server_kernel(".batch4_validate_checkpoint")(saved, batch, task)
      expected_task <- batch$tasks[i, , drop = FALSE]
      identities <- vapply(names(expected_task), function(name) {
        identical(saved$task[[name]], expected_task[[name]])
      }, logical(1))
      if (!all(identities) || !identical(saved$run_spec$B, expected_task$B) ||
          !identical(saved$run_spec$B_boot, expected_task$B_boot)) {
        stop("Trial task or numerical budget changed: ", task)
      }
      if (!is.null(context_signature)) {
        execution <- saved$production_execution
        if (is.null(execution) || is.null(saved$kernel_record) ||
            !identical(execution$execution_origin, "production_runtime_fresh_trial") ||
            !identical(execution$test_only, FALSE) ||
            !identical(execution$task_id, task) ||
            !identical(execution$context_signature, context_signature) ||
            !identical(execution$source_fingerprints, search$source_fingerprints) ||
            !identical(execution$integrity_signature, server_kernel(".simulation_signature")(
              execution[setdiff(names(execution), "integrity_signature")])) ||
            !identical(saved$record$kernel_record_signature,
              server_kernel(".simulation_signature")(saved$kernel_record))) {
          stop("Trial production execution evidence changed: ", task)
        }
      }
      expected <- server_kernel(".batch4_put_record")(
        server_kernel(".batch4_blank_records")(batch), i, saved$record, "completed")
      if (!identical(as.list(expected[i, , drop = FALSE]),
                     as.list(result$records[i, , drop = FALSE]))) stop("Record/checkpoint mismatch: ", task)
    }
  }
  complete
}

server_collect <- function(root, directory) {
  context <- server_read_plan(root, directory)
  lock <- server_lock(context$root, "collection")
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  locks <- list.dirs(file.path(root, "locks"), recursive = FALSE, full.names = TRUE)
  if (length(setdiff(locks, lock))) stop("Candidate locks remain; collect after workers end.")
  complete <- server_check_records(context$search, root)
  result <- server_kernel(".calibration_handoff_write")(context$search, root, complete)
  if (!is.null(result$adapter$frozen_design)) {
    saveRDS(result$adapter$frozen_design, file.path(root, "frozen_design.rds"), version = 3L)
    utils::write.csv(result$adapter$frozen_design$target_rule$mapping,
      file.path(root, "selected_M_map.csv"), row.names = FALSE)
  }
  cat("Calibration status:", result$evidence$status, "\n")
  cat("Readiness:", result$adapter$status, "\n")
  cat("Independent validation executions: 0\n")
  invisible(result)
}

server_status <- function(root, directory) {
  manifest <- server_read_manifest(root, directory)
  rows <- lapply(manifest$candidate_ids, function(id) {
    path <- file.path(root, "candidates", id, "checkpoint.rds")
    statuses <- if (file.exists(path)) readRDS(path)$records$status else character()
    requested <- 2L * manifest$budget$R
    data.frame(candidate_id = id, requested = requested,
      completed = sum(statuses == "completed"), failed = sum(statuses == "failed"),
      remaining = requested - sum(statuses == "completed"))
  })
  if (length(rows)) print(do.call(rbind, rows), row.names = FALSE) else cat("Empty shortlist.\n")
  invisible(manifest)
}

# A killed job can leave a mkdir lock. Recovery is explicit and requires the
# scheduler to confirm that its owning job is absent from the active queue.
server_unlock <- function(root, name, directory) {
  context <- server_read_plan(root, directory)
  if (!name %in% c(context$manifest$candidate_ids, "collection")) stop("Unknown lock owner.")
  path <- file.path(root, "locks", paste0(name, ".lock"))
  owner <- jsonlite::read_json(file.path(path, "owner.json"), simplifyVector = TRUE)
  if (!is.character(owner$job_id) || !grepl("^[0-9]+$", owner$job_id)) {
    stop("Lock has no verifiable Slurm owner. Inspect it manually.")
  }
  queue <- system2("squeue", c("--noheader", "--jobs", owner$job_id),
                    stdout = TRUE, stderr = TRUE)
  if (!is.null(attr(queue, "status")) || any(nzchar(trimws(queue)))) {
    stop("The owner is active or its scheduler state could not be verified.")
  }
  saveRDS(owner, file.path(root, "logs", paste0("recovered_", name, "_",
    owner$job_id, "_", Sys.getpid(), ".rds")))
  unlink(path, recursive = TRUE)
  if (dir.exists(path)) stop("Lock recovery failed.")
  cat("Recovered lock after owner left active queue:", name, owner$job_id, "\n")
}

server_main <- function(args, directory) {
  if (length(args) < 2L) stop("Use preflight CONFIG, prepare CONFIG, worker PLAN SLOT, collect PLAN, status PLAN, or unlock PLAN OWNER.")
  command <- args[[1L]]
  if (command == "preflight" && length(args) == 2L) return(server_preflight(args[[2L]]))
  if (command == "prepare" && length(args) == 2L) return(server_prepare(args[[2L]], directory))
  if (command == "worker" && length(args) == 3L) return(server_worker(args[[2L]], args[[3L]], directory))
  if (command == "collect" && length(args) == 2L) return(server_collect(args[[2L]], directory))
  if (command == "status" && length(args) == 2L) return(server_status(args[[2L]], directory))
  if (command == "unlock" && length(args) == 3L) return(server_unlock(args[[2L]], args[[3L]], directory))
  stop("Unknown command or incorrect argument count.")
}

if (sys.nframe() == 0L) {
  file <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
  if (length(file) != 1L) stop("Run this file with Rscript --vanilla.")
  args <- commandArgs(trailingOnly = TRUE)
  tryCatch(server_main(args, dirname(normalizePath(file, mustWork = TRUE))), error = function(e) {
    if (length(args) >= 2L && args[[1L]] %in% c("worker", "collect", "status", "unlock") &&
        dir.exists(file.path(args[[2L]], "logs"))) {
      path <- file.path(args[[2L]], "logs", paste0("external_failure_", Sys.getpid(), "_",
        format(Sys.time(), "%Y%m%dT%H%M%OS6", tz = "UTC"), ".rds"))
      saveRDS(list(command = args, message = conditionMessage(e),
        job_id = Sys.getenv("SLURM_JOB_ID"), formal_validation_trials_executed = 0L), path)
      message("External-controller failure snapshot: ", path)
    }
    stop(e)
  })
}
