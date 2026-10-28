# Batch 12 static resource assessment. Purpose: freeze a local execution profile
# and cost/storage evidence without allocating patients, reservoirs or draws.
# Inputs: candidate preparation, explicit budget, observed host, source version.
# Output: JSON-safe resource plan and unresolved launch blockers. Manuscript
# 3862145, Section 4.2/Supp S2; engineering evidence is not calibration evidence.

.preflight12_resource_number <- function(value, label, integer = FALSE, minimum = 0) {
  if (!is.numeric(value) || length(value) != 1L || !is.finite(value) ||
      value < minimum || (integer && value != floor(value))) stop(paste("Invalid", label), call. = FALSE)
  as.numeric(value)
}

.preflight12_resource_file_evidence <- function(root) {
  # Only existing file metadata/small compact-envelope metadata are read.
  folder <- file.path(root, "results/batch7_debug/20261027_batch7/calibration_handoff_debug")
  candidates <- file.path(folder, "candidates")
  all_files <- if (dir.exists(candidates)) list.files(candidates, recursive = TRUE,
    full.names = TRUE, all.files = FALSE) else character()
  compact <- all_files[basename(dirname(all_files)) == "trials" & grepl("[.]rds$", all_files)]
  rep_dirs <- if (dir.exists(candidates)) list.dirs(candidates, recursive = TRUE,
    full.names = TRUE) else character()
  rep_dirs <- rep_dirs[basename(dirname(rep_dirs)) == "representative_audits"]
  stat <- function(paths) {
    sizes <- as.numeric(file.info(paths)$size)
    if (!length(sizes)) return(list(count = 0L, minimum_bytes = NULL,
      median_bytes = NULL, maximum_bytes = NULL, total_bytes = 0))
    list(count = length(sizes), minimum_bytes = min(sizes),
      median_bytes = unname(stats::median(sizes)), maximum_bytes = max(sizes), total_bytes = sum(sizes))
  }
  representative_sizes <- vapply(rep_dirs, function(path) {
    sum(file.info(list.files(path, recursive = TRUE, full.names = TRUE))$size)
  }, numeric(1))
  envelope <- if (length(compact)) readRDS(compact[[1L]]) else NULL
  envelope_metadata <- if (is.null(envelope)) NULL else list(
    schema = envelope$schema, B = as.numeric(envelope$task$B),
    B_boot = as.numeric(envelope$task$B_boot), field_names = as.list(names(envelope)),
    production_execution_fields = as.list(names(envelope$production_execution)),
    compact_contains_raw_prediction_or_bootstrap_draws = FALSE)
  files <- file.path(folder, c("search_spec.rds", "calibration_evidence.rds"))
  files <- files[file.exists(files)]
  list(source_directory = sub(paste0(root, "/"), "", folder, fixed = TRUE),
    compact = stat(compact), representative_audits = list(count = length(rep_dirs),
      minimum_bytes = if (length(representative_sizes)) min(representative_sizes) else NULL,
      median_bytes = if (length(representative_sizes)) unname(stats::median(representative_sizes)) else NULL,
      maximum_bytes = if (length(representative_sizes)) max(representative_sizes) else NULL,
      total_bytes = sum(representative_sizes)), compact_envelope_metadata = envelope_metadata,
    metadata_files = lapply(files, function(path) list(file = basename(path),
      bytes = as.numeric(file.info(path)$size), md5 = unname(tools::md5sum(path)))),
    applicability = paste("Observed Batch 7 R=5/B=50/B_boot=100 envelopes only;",
      "not a formal-budget storage or peak-memory bound. No old artifact is modified."))
}

.preflight12_resource_static_engine <- function(root) {
  relative_paths <- tsah_source_path(c("calibration_production.R", "simulation_replicates.R", "simulation_reservoir.R"))
  paths <- file.path(root, relative_paths)
  text <- lapply(paths, function(path) if (file.exists(path)) paste(readLines(path, warn = FALSE), collapse = "\n") else "")
  names(text) <- basename(paths)
  producer <- text[["calibration_production.R"]]; runner <- text[["simulation_replicates.R"]]
  list(source_files = lapply(paths, function(path) list(
      file = relative_paths[match(path, paths)], exists = file.exists(path),
      md5 = if (file.exists(path)) unname(tools::md5sum(path)) else NULL)),
    eagerly_prepares_all_scenario_replicate_reservoirs =
      grepl("lapply(seq_len(budget$R)", producer, fixed = TRUE) &&
      grepl("make_stage2_reservoir(capacity", producer, fixed = TRUE),
    hashes_full_production_context_per_trial =
      grepl(".simulation_signature(batch$production_context)", runner, fixed = TRUE),
    compact_all_trials = grepl('saved <- list(schema = "tsah_ec_pilot_trial_v1"', runner, fixed = TRUE),
    representative_tasks_are_predeclared = grepl('c("H0", "H1"), profile, "00001"', producer, fixed = TRUE),
    failure_snapshot_includes_completed_result = grepl("completed_result = result", runner, fixed = TRUE),
    execution_is_serial = grepl("for (id in names(search$batches))", producer, fixed = TRUE) &&
      !grepl("parallel::|future::|foreach::", producer),
    full_context_hash_includes_reservoirs = TRUE,
    formal_preparer_called_by_this_assessment = FALSE)
}

# Purpose/input/output above. This function intentionally cannot certify host
# capacity from small-pilot timings or compact-file sizes; blockers stay explicit.
preflight12_resource_plan <- function(preparation, budget, host_snapshot, source_version) {
  if (!is.list(preparation) || !is.list(preparation$config) || !is.list(budget) ||
      !is.list(host_snapshot) || is.null(source_version)) stop("Resource plan needs explicit inputs.", call. = FALSE)
  R <- .preflight12_resource_number(budget$R, "R", TRUE, 1)
  B <- .preflight12_resource_number(budget$B, "B", TRUE, 1)
  K_boot <- .preflight12_resource_number(budget$B_boot, "B_boot", TRUE, 1)
  if (R != 2000 || B != 1000 || K_boot != 1000) stop("Batch12 freezes R=2000, B=B_boot=1000.", call. = FALSE)
  shortlist <- preparation$shortlist_ids
  if (is.null(shortlist)) shortlist <- character()
  if (!is.character(shortlist) || anyNA(shortlist) || anyDuplicated(shortlist) ||
      length(shortlist) > 3L) stop("At most three distinct shortlisted mapping IDs are required.", call. = FALSE)
  cfg <- preparation$config
  if (!is.numeric(cfg$candidates) || !length(cfg$candidates) || anyNA(cfg$candidates) ||
      any(!is.finite(cfg$candidates)) || any(cfg$candidates < 1)) stop("Missing frozen M grid.", call. = FALSE)
  capacity_M <- max(cfg$candidates)
  root <- if (is.null(host_snapshot$project_root)) getwd() else host_snapshot$project_root
  root <- normalizePath(root, mustWork = TRUE)
  observed <- .preflight12_resource_file_evidence(root)
  engine <- .preflight12_resource_static_engine(root)
  k <- length(shortlist); tasks <- 2 * R * k
  max_tasks <- 2 * R * 3L
  # Reservoirs are shared by all candidate mappings, not regenerated per mapping.
  reservoirs <- if (k > 0L) 2 * R else 0
  rows_per_reservoir <- 230 + 2 * capacity_M
  numeric_payload <- reservoirs * rows_per_reservoir * (3 * 4 + 3 * 8)
  stage2_probabilities <- lapply(shortlist, function(id) {
    item <- preparation$candidates[[id]]
    map <- item$target_rule$mapping
    if (!is.data.frame(map) || !all(c("x", "M") %in% names(map))) stop("Shortlist mapping missing.", call. = FALSE)
    expected_x <- seq.int(cfg$r_L + 1L, cfg$r_U - 1L)
    if (!identical(as.integer(map$x), as.integer(expected_x)) || anyNA(map$M) ||
        any(!map$M %in% c(0, cfg$candidates))) stop("Incomplete or out-of-grid resource mapping.", call. = FALSE)
    active <- map$x[map$M > 0]
    p0 <- sum(stats::dbinom(active, cfg$n_S, cfg$p0))
    p1 <- sum(stats::dbinom(active, cfg$n_S, cfg$p1))
    list(candidate_id = id, H0_probability_of_stage2 = p0,
      H1_probability_of_stage2 = p1, expected_stage2_tasks_reference_only = R * (p0 + p1),
      interpretation = "Binomial gate/M>0 workload expectation; not hybrid positive-decision probabilities.")
  })
  rates <- list(planning_seconds = 112.337, planning_cohorts = 80000,
    bootstrap_seconds = 1225.1460000000004, bootstrap_draws = 80000,
    source = "results/batch11_pilot/20261027_batch11/runtime.json",
    applicability = "Observed working/Normal hybrid pilot kernels; no Firth/fallback; excludes formal preparation/hash/I/O overhead.")
  planning_unit <- rates$planning_seconds / rates$planning_cohorts
  bootstrap_unit <- rates$bootstrap_seconds / rates$bootstrap_draws
  workload <- list(shortlisted_candidates = k, shortlist_cap = 3L, scenarios = list("H0", "H1"),
    R_per_candidate_per_scenario = R, B = B, B_boot = K_boot,
    requested_trial_tasks = tasks, requested_trial_tasks_cap = max_tasks,
    stage2_execution_range = list(minimum = 0, maximum = tasks),
    planning_cohort_range = list(minimum = 0, maximum = tasks * B),
    primary_bootstrap_draw_range = list(minimum = 0, maximum = tasks * K_boot),
    including_whole_analysis_fallback_attempt_range = list(minimum = 0, maximum = 2 * tasks * K_boot),
    full_shortlist_cap = list(stage2 = max_tasks, planning_cohorts = max_tasks * B,
      primary_bootstrap_draws = max_tasks * K_boot, both_branch_bootstrap_attempts = 2 * max_tasks * K_boot),
    candidate_reference_expectations = stage2_probabilities,
    shared_reservoirs_eager_preparation = reservoirs, capacity_M = capacity_M,
    rows_per_reservoir = rows_per_reservoir,
    numeric_covariate_payload_bytes_only = numeric_payload,
    numeric_payload_interpretation = paste("Arithmetic for three integer and three double columns;",
      "excludes IDs, component labels, lists, streams, signatures, serialized copies and R overhead; not peak memory."))
  storage <- list(policy = "all compact checkpoints; predeclared H0/H1 replicate 1 full audits per mapping; all failure snapshots",
    compact_checkpoints = tasks, representative_full_audits = 2 * k,
    representative_selection = "scenario H0/H1, replicate 00001, before outcomes",
    checkpoint_proxy_bytes_at_observed_debug_maximum = if (is.null(observed$compact$maximum_bytes)) NULL else
      tasks * observed$compact$maximum_bytes,
    representative_proxy_bytes_at_observed_debug_maximum = if (is.null(observed$representative_audits$maximum_bytes)) NULL else
      2 * k * observed$representative_audits$maximum_bytes,
    full_budget_representative_audit_bound_bytes = NULL, failure_storage_bound_bytes = NULL,
    metadata_reservoir_and_atomic_copy_bound_bytes = NULL, storage_reserve_bytes = NULL,
    use_batch11_per_draw_full_audit_as_formal_multiplier = FALSE,
    interpretation = "Debug size proxies are not an allocation or capacity certificate; failure/metadata/copy and full-budget audit sizes remain unbounded.",
    historical_evidence = observed)
  issue <- function(code, detail) list(code = code, severity = "blocking", detail = detail)
  issues <- list(
    issue("formal_peak_memory_unmeasured", "No measured formal-context peak memory or serialization-copy bound; 16 GiB availability alone is insufficient evidence."),
    issue("formal_storage_reserve_unallocated", "No justified full-budget representative/failure/metadata/copy bound or reserved disk allocation is frozen."),
    issue("full_context_hash_cost_unmeasured", "Current runner hashes the complete shared-reservoir context per trial; formal-scale runtime and transient serialization cost are unmeasured."))
  for (field in c("logical_cpus", "physical_cpus", "ram_bytes", "disk_available_bytes")) {
    value <- host_snapshot[[field]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value) || value <= 0) {
      issues[[length(issues) + 1L]] <- issue(paste0("missing_host_", field), paste("No valid observed", field))
    }
  }
  if (!all(vapply(engine[c("eagerly_prepares_all_scenario_replicate_reservoirs",
      "hashes_full_production_context_per_trial", "compact_all_trials",
      "representative_tasks_are_predeclared", "execution_is_serial")], isTRUE, logical(1)))) {
    issues[[length(issues) + 1L]] <- issue("static_engine_shape_changed", "Reassess the storage, eager-preparation and serial-runtime assumptions before launch.")
  }
  list(schema = "tsah_ec_preflight12_resource_plan_v1", resource_readiness = "not_ready",
    source_version = source_version, host_snapshot = host_snapshot,
    profile = list(profile_id = "local_serial_workers1", location = "current_local_host",
      workers = 1L, parallel_enabled = FALSE, scheduler = "none", cloud_or_ssh_submission = FALSE,
      formal_launch_permitted = FALSE), budget = budget, workload = workload,
    cost_table = list(observed_kernel_rates = rates,
      planning_seconds_per_cohort = planning_unit, hybrid_bootstrap_seconds_per_draw = bootstrap_unit,
      illustrative_planning_seconds_if_all_stage2 = tasks * B * planning_unit,
      illustrative_primary_hybrid_bootstrap_seconds_if_all_stage2 = tasks * K_boot * bootstrap_unit,
      illustrative_sum_hours_if_all_stage2 = tasks * (B * planning_unit + K_boot * bootstrap_unit) / 3600,
      both_branch_hybrid_rate_work_equivalent_hours = 2 * tasks * K_boot * bootstrap_unit / 3600,
      measured_formal_context_hash_seconds = NULL, runtime_guarantee = FALSE,
      interpretation = "Work-unit arithmetic only; gates can reduce work; fallback/Firth/full-context hashing/I/O/preparation can add costs. Both-branch figure reuses hybrid rate for illustration, not a runtime upper bound."),
    storage_table = storage, static_engine_assessment = engine, readiness_issues = issues,
    preflight_execution_counts = list(patient_generations = 0L, reservoir_generations = 0L,
      bootstrap_draws = 0L, complete_trial_executions = 0L, formal_calibration = 0L, formal_validation = 0L))
}
