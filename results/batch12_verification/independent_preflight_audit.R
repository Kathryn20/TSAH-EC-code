# Independent, deterministic Batch 12 auditor. It never sources the design engine,
# draws random variates, constructs patients, fits models, or launches trials.
# Inputs: saved preflight directory and output directory. Outputs: own audit only.
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[1L] else "results/batch12_preflight/20261027_batch12"
out <- if (length(args) > 1L) args[2L] else "results/batch12_verification/20261027_batch12"
dir.create(out, recursive = TRUE, showWarnings = FALSE)
.libPaths(c(normalizePath(".prototype-lib", mustWork = FALSE), .libPaths()))
stopifnot(requireNamespace("jsonlite", quietly = TRUE))
rng_before <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
  get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
} else NULL
checks <- list()
check <- function(name, test, detail = NULL) {
  ok <- isTRUE(test)
  checks[[length(checks) + 1L]] <<- list(name = name, passed = ok, detail = detail)
  if (!ok) stop("Independent check failed: ", name, call. = FALSE)
  invisible(ok)
}
near <- function(x, y, tol = 1e-11) {
  identical(is.na(x), is.na(y)) && all(abs(x[!is.na(x)] - y[!is.na(y)]) <= tol)
}
own_md5 <- function(value) {
  path <- tempfile("batch12-independent-", tmpdir = out)
  on.exit(unlink(path))
  writeBin(serialize(value, NULL, version = 3L), path)
  unname(tools::md5sum(path))
}

# An alternative exact identity avoids the production finite sum in a_E:
# P{Beta(A,B) > Beta(C,D)} = P{K >= C}, K~BetaBin(C+D-1,A,B),
# because the beta CDF is an integer-binomial upper tail.
own_prep <- function(x, m, etas = (90:99)/100) {
  bb <- function(n, a, b) {
    k <- 0:n
    exp(lchoose(n, k) + lbeta(a + k, b + n - k) - lbeta(a, b))
  }
  pe <- bb(m, 1 + x, 69 - x)
  pc <- bb(m, 9, 11)
  n <- m + 19L
  conditional <- vapply(0:m, function(s) {
    mass <- bb(n, 1 + x + s, 69 - x + m - s)
    tail <- rev(cumsum(rev(mass)))
    pop <- tail[9L + (0:m) + 1L]
    vapply(etas, function(eta) sum(pc[pop >= eta]), numeric(1))
  }, numeric(length(etas)))
  as.vector(conditional %*% pe)
}

# Enumerate by treatment success count, rather than the production outer matrix.
own_q <- function(m, pe, pc = .45) {
  if (m == 0L) return(0)
  k <- 0:m
  cprob <- dbinom(k, m, pc)
  cutoff <- qnorm(.95)
  conditional <- vapply(k, function(e) {
    difference <- e/m - k/m
    variance <- (e/m)*(1-e/m)/m + (k/m)*(1-k/m)/m
    reject <- ifelse(variance > 0, difference > cutoff * sqrt(variance), difference > 0)
    sum(cprob[reject])
  }, numeric(1))
  sum(dbinom(k, m, pe) * conditional)
}

# Invert binomial tails independently of the production qbeta implementation.
own_cp <- function(k, n, side) {
  if (side == "lower") {
    if (k == 0L) return(0)
    return(uniroot(function(p) pbinom(k - 1L, n, p, lower.tail = FALSE) - .025,
                   c(0, 1), tol = 1e-14)$root)
  }
  if (k == n) return(1)
  uniroot(function(p) pbinom(k, n, p) - .025, c(0, 1), tol = 1e-14)$root
}

audit_preparation <- function(p) {
  cfg <- p$config
  expected <- list(n_S = 68L, r_L = 28L, r_U = 45L,
    experimental_prior = c(1, 1), control_prior = c(9, 11), theta_L = .10,
    candidates = 140:200, eta_grid = (90:99)/100,
    theta_U_grid = seq.int(35L, 60L, by = 5L)/100,
    p0 = .45, p1 = .60, alpha_star = .05, c0 = .05, c1 = .8,
    reference_c0 = .10, reference_c1 = .8, max_shortlist = 3L,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    grid_scope = "manuscript_grid")
  for (name in names(expected)) check(paste0("search_spec_", name),
    isTRUE(all.equal(cfg[[name]], expected[[name]], tolerance = 0, check.attributes = FALSE)))
  pairs <- expand.grid(eta = expected$eta_grid, theta_U = expected$theta_U_grid)
  pairs <- pairs[order(pairs$eta, pairs$theta_U), , drop = FALSE]
  rownames(pairs) <- NULL
  check("all_60_pairs", p$threshold_pair_count == 60L && length(p$pair_mappings) == 60L &&
    nrow(p$aliases) == 60L && near(p$aliases$eta, pairs$eta, 0) &&
    near(p$aliases$theta_U, pairs$theta_U, 0))
  check("preparation_integrity", identical(p$preparation_signature,
    own_md5(p[setdiff(names(p), "preparation_signature")])))
  keys <- character(60)
  trace_count <- 0L
  for (i in seq_len(60L)) {
    map <- p$pair_mappings[[sprintf("pair-%03d", i)]]
    check(paste0("complete_mapping_", i), identical(as.integer(map$mapping$x), 29:44) &&
      length(map$path_results) == 16L && map$config$eta == pairs$eta[i] &&
      map$config$theta_U == pairs$theta_U[i] && identical(map$calibration_status, "not_evaluated"))
    for (j in seq_len(16L)) {
      trace <- map$path_results[[j]]
      grid <- trace$grid
      check(paste0("grid_and_status_", i, "_", j),
        identical(as.integer(grid$m), 140:200) && nrow(grid) == 61L &&
        all(is.finite(grid$PreP) & grid$PreP >= 0 & grid$PreP <= 1) &&
        identical(trace$config$expansion, FALSE) && trace$config$x == 28L + j &&
        trace$config$n_S == 68L && trace$config$M_cap == 200L &&
        identical(as.integer(trace$config$searched_candidates), 140:200))
      same_eta_first <- which(pairs$eta == pairs$eta[i])[1L]
      check(paste0("same_eta_same_PreP_", i, "_", j), identical(grid$PreP,
        p$pair_mappings[[same_eta_first]]$path_results[[j]]$grid$PreP))
      eligible <- grid$m[grid$PreP >= pairs$theta_U[i]]
      chosen <- if (length(eligible)) min(eligible) else 0L
      status <- if (length(eligible)) "selected" else if (max(grid$PreP) < .1) {
        "post_continuation_futility"
      } else "target_size_infeasible_within_grid"
      check(paste0("minimum_M_", i, "_", j), chosen == trace$M &&
        chosen == map$mapping$M[j] && identical(trace$status, status) &&
        identical(map$mapping$status[j], status) && near(map$mapping$max_PreP[j], max(grid$PreP)))
      trace_count <- trace_count + nrow(grid)
    }
    keys[i] <- paste(map$mapping$M, collapse = ":")
  }
  representatives <- !duplicated(keys)
  candidate_order <- p$aliases$candidate_id[representatives]
  check("deduplicate_full_M_vectors", p$unique_mapping_count == sum(representatives) &&
    identical(names(p$candidates), candidate_order) &&
    all(outer(keys, keys, "==") == outer(p$aliases$candidate_id, p$aliases$candidate_id, "==")))
  for (id in candidate_order) {
    first <- which(p$aliases$candidate_id == id)[1L]
    candidate <- p$candidates[[id]]
    check(paste0("alias_representative_", id), candidate$eta == pairs$eta[first] &&
      candidate$theta_U == pairs$theta_U[first] &&
      identical(candidate$target_rule$mapping$M, as.integer(p$pair_mappings[[first]]$mapping$M)) &&
      identical(candidate$target_rule$calibration_status, "not_calibrated"))
    check(paste0("frozen_map_integrity_", id), identical(candidate$target_rule$integrity$payload_md5,
      own_md5(unclass(candidate$target_rule)[setdiff(names(candidate$target_rule), "integrity")])) &&
      identical(candidate$target_rule$manuscript_commit, expected$manuscript_commit))
    expected_id <- paste0("candidate-", substr(own_md5(list(
      fixed = cfg[setdiff(names(cfg), c("eta_grid", "theta_U_grid"))],
      x = p$pair_mappings[[first]]$mapping$x,
      M = as.integer(p$pair_mappings[[first]]$mapping$M))), 1L, 16L))
    check(paste0("candidate_identity_", id), identical(id, expected_id) &&
      identical(candidate$target_rule$rule_id, id))
  }
  spot <- data.frame(x = c(29L, 31L, 32L, 32L, 35L, 41L, 44L),
                    m = c(140L, 200L, 188L, 189L, 200L, 140L, 200L))
  spot_rows <- list()
  for (i in seq_len(nrow(spot))) {
    recomputed <- own_prep(spot$x[i], spot$m[i])
    observed <- vapply(expected$eta_grid, function(eta) {
      pair <- which(pairs$eta == eta)[1L]
      path <- p$pair_mappings[[pair]]$path_results[[spot$x[i] - 28L]]
      path$grid$PreP[match(spot$m[i], path$grid$m)]
    }, numeric(1))
    check(paste0("independent_PoP_PreP_", spot$x[i], "_", spot$m[i]), near(observed, recomputed))
    spot_rows[[i]] <- data.frame(x = spot$x[i], m = spot$m[i], eta = expected$eta_grid,
      observed = observed, independent = recomputed, error = observed - recomputed)
  }
  utils::write.csv(do.call(rbind, spot_rows), file.path(out, "independent_prep_spots.csv"), row.names = FALSE)
  ms <- sort(unique(unlist(lapply(p$candidates, function(z) z$target_rule$mapping$M))))
  qs <- data.frame(m = ms, q0 = vapply(ms, own_q, numeric(1), pe = .45),
                   q1 = vapply(ms, own_q, numeric(1), pe = .60))
  tab <- p$candidate_table
  independent_rows <- lapply(names(p$candidates), function(id) {
    candidate <- p$candidates[[id]]
    map <- candidate$target_rule$mapping
    e0 <- pbinom(44, 68, .45, lower.tail = FALSE)
    e1 <- pbinom(44, 68, .60, lower.tail = FALSE)
    maximum <- e1 + sum(dbinom(map$x, 68, .60) * (map$M > 0L))
    feasible <- e0 <= .05 && maximum >= .8
    pi0 <- if (feasible) e0 + sum(dbinom(map$x, 68, .45) * qs$q0[match(map$M, qs$m)]) else NA_real_
    pi1 <- if (feasible) e1 + sum(dbinom(map$x, 68, .60) * qs$q1[match(map$M, qs$m)]) else NA_real_
    enrollment <- if (feasible) 68 + 2 * sum(dbinom(map$x, 68, .60) * map$M) else NA_real_
    row <- tab[tab$candidate_id == id, , drop = FALSE]
    check(paste0("independent_reference_", id), nrow(row) == 1L &&
      near(row$null_early_positive, e0) && near(row$alternative_early_positive, e1) &&
      near(row$pi1_max, maximum) && identical(row$feasible, feasible) &&
      near(row$pi_tilde_0, pi0) && near(row$pi_tilde_1, pi1) &&
      near(row$reference_expected_enrollment, enrollment) &&
      row$max_M == max(map$M) && row$mean_M == mean(map$M) &&
      identical(row$reference_pass, feasible && pi0 <= .1 && pi1 >= .8))
    data.frame(candidate_id = id, reference_pass = feasible && pi0 <= .1 && pi1 >= .8,
      enrollment = enrollment, pi0 = pi0, pi1 = pi1, max_M = max(map$M), mean_M = mean(map$M),
      eta = candidate$eta, theta_U = candidate$theta_U)
  })
  independent <- do.call(rbind, independent_rows)
  export <- p$reference_q
  index <- match(export$m, qs$m)
  check("saved_reference_cache_exact", !anyNA(index) && !anyDuplicated(export$m) &&
    near(export$q_tilde_0, qs$q0[index]) && near(export$q_tilde_1, qs$q1[index]) &&
    all(export$p0 == .45 & export$p1 == .60 & export$alpha_star == .05))
  keep <- independent[independent$reference_pass, , drop = FALSE]
  ranked <- head(keep$candidate_id[order(keep$enrollment, -keep$pi1, keep$max_M,
    keep$mean_M, keep$eta, keep$theta_U)], 3L)
  check("independent_reference_shortlist", identical(p$shortlist_ids, ranked))
  utils::write.csv(qs, file.path(out, "independent_reference_q.csv"), row.names = FALSE)
  utils::write.csv(independent, file.path(out, "independent_candidate_reference.csv"), row.names = FALSE)
  list(threshold_pairs = 60L, continuation_paths_per_pair = 16L,
       saved_trace_cells = trace_count, unique_mappings = nrow(independent),
       independent_PoP_PreP_checks = 70L, shortlist_ids = ranked)
}

audit_mc <- function() {
  upper80 <- own_cp(80L, 2000L, "upper")
  upper81 <- own_cp(81L, 2000L, "upper")
  lower1635 <- own_cp(1635L, 2000L, "lower")
  lower1636 <- own_cp(1636L, 2000L, "lower")
  check("CP_null_cutoff_80", upper80 <= .05 && upper81 > .05)
  check("CP_alternative_cutoff_1636", lower1635 < .8 && lower1636 >= .8)
  check("CP_beta_endpoint_agreement", near(c(upper80, upper81, lower1635, lower1636),
    c(qbeta(.975,81,1920),qbeta(.975,82,1919),qbeta(.025,1635,366),qbeta(.025,1636,365))))
  list(R = 2000L, confidence = .95, one_sided_endpoint = .975,
    null_maximum_positive_plus_unresolved = 80L, alternative_minimum_positive = 1636L,
    U0_r80 = upper80, U0_r81 = upper81, L1_r1635 = lower1635, L1_r1636 = lower1636,
    rule = "U(r0+u0)<=.05 and L(r1)>=.80; incomplete execution cannot hand off winner")
}

audit_streams <- function(path) {
  # parallel's namespace startup otherwise samples a default socket port even
  # though nextRNGStream itself only advances integer states. No worker opens.
  old_port <- Sys.getenv("R_PARALLEL_PORT", unset = NA_character_)
  on.exit(if (is.na(old_port)) Sys.unsetenv("R_PARALLEL_PORT") else
    Sys.setenv(R_PARALLEL_PORT = old_port), add = TRUE)
  Sys.setenv(R_PARALLEL_PORT = "11000")
  invisible(loadNamespace("parallel"))
  schedule <- utils::read.csv(path, stringsAsFactors = FALSE)
  historical_roots <- c("results/batch4_pilots", "results/batch5_debug", "results/batch6_debug",
    "results/batch7_debug", "results/batch8_pilot", "results/batch9_pilot",
    "results/batch10_pilot", "results/batch11_pilot", "results/calibration", "results/validation")
  ledgers <- unlist(lapply(historical_roots[dir.exists(historical_roots)], list.files,
    pattern = "^rng_schedule\\.csv$", recursive = TRUE, full.names = TRUE), use.names = FALSE)
  previous <- unique(unlist(lapply(ledgers, function(p) {
    d <- utils::read.csv(p, stringsAsFactors = FALSE)
    stopifnot("rng_state" %in% names(d))
    d$rng_state
  })))
  check("prior_registry_all_batches_4_to_11", length(previous) == 1884L,
        list(ledger_count = length(ledgers), unique_states = length(previous)))
  check("44000_new_states_no_overlap", nrow(schedule) == 44000L &&
    !anyNA(schedule$rng_state) && !anyDuplicated(schedule$rng_state) &&
    !any(schedule$rng_state %in% previous))
  ordered <- schedule[order(schedule$stream_index), , drop = FALSE]
  check("whole_stream_indices", identical(as.integer(ordered$stream_index), 0:43999))
  state <- as.integer(strsplit(ordered$rng_state[1L], ":", fixed = TRUE)[[1L]])
  check("LEcuyer_state_encoding", length(state) == 7L && state[1L] %% 100 == 7L)
  states_equal <- TRUE
  for (i in seq_len(nrow(ordered))) {
    if (!identical(paste(state, collapse = ":"), ordered$rng_state[i])) states_equal <- FALSE
    if (i < nrow(ordered)) state <- parallel::nextRNGStream(state)
  }
  check("all_reserved_state_transitions", states_equal)
  check("scenario_and_component_slots", all(schedule$phase == "calibration") &&
    all(schedule$root_substream_offset == 3L) &&
    identical(sort(unique(schedule$scenario_id)), c("H0", "H1")) &&
    length(unique(schedule$component)) == 11L &&
    all(table(schedule$scenario_id, schedule$replicate_id) == 11L) &&
    max(schedule$replicate_id) == 2000L)
  components <- schedule$component[schedule$scenario_id == "H0" & schedule$replicate_id == 1L]
  expected_indices <- 22L * (schedule$replicate_id - 1L) +
    2L * (match(schedule$component, components) - 1L) + match(schedule$scenario_id, c("H0", "H1")) - 1L
  check("scenario_rep_component_bindings", identical(as.integer(schedule$stream_index),
    as.integer(expected_indices)))
  list(historical_unique_states = length(previous), historical_ledger_count = length(ledgers),
    new_reserved_component_states = nrow(schedule), random_variates_generated = 0L,
    shared_between_candidates = TRUE)
}

audit_bundle <- function(p) {
  manifest <- readRDS(file.path(root, "manifest.rds"))
  manifest_json <- jsonlite::read_json(file.path(root, "manifest.json"), simplifyVector = FALSE)
  spec <- manifest$specification
  resource <- readRDS(file.path(root, "resource_plan.rds"))
  guard <- jsonlite::read_json(file.path(root, "no_data_guard.json"), simplifyVector = TRUE)
  register <- readRDS(file.path(root, "downstream_rule_register.rds"))
  tasks <- utils::read.csv(file.path(root, "requested_tasks_not_executed.csv"), stringsAsFactors = FALSE)
  check("manifest_integrity", identical(manifest$integrity_signature,
    own_md5(manifest[setdiff(names(manifest), "integrity_signature")])))
  check("manifest_no_winner_or_launch", identical(manifest$launch_authorized, FALSE) &&
    is.null(manifest$selected_candidate_id) && identical(manifest$readiness, "not_ready") &&
    identical(manifest$calibration_status, "not_started") &&
    identical(manifest$validation_status, "not_started"))
  check("winner_is_actual_JSON_null", "selected_candidate_id" %in% names(manifest_json) &&
    is.null(manifest_json$selected_candidate_id) &&
    identical(manifest_json$launch_authorized, FALSE))
  check("manifest_preparation_binding", identical(manifest$preparation_signature, p$preparation_signature) &&
    identical(manifest$reference_shortlist_ids, p$shortlist_ids) &&
    manifest$threshold_pairs == 60L && manifest$unique_mappings == p$unique_mapping_count)
  check("explicit_primary_method_and_budget", identical(spec$budget, list(R=2000L,B=1000L,B_boot=1000L)) &&
    identical(spec$methods$source_ps, "working_six_main_effects_MLE_Firth_retry") &&
    identical(spec$methods$prediction, "original_Normal_reference_prior_shared_mu_sigma2") &&
    identical(spec$launch_authorized, FALSE))
  check("exact_MC_frozen", spec$mc$confidence == .95 && spec$mc$endpoint_one_sided_confidence == .975 &&
    spec$mc$null_upper_max == .05 && spec$mc$alternative_lower_min == .8 &&
    identical(spec$mc$adaptive_R_seed_threshold_or_grid_changes, FALSE))
  check("all_frozen_sources_match_current_files", all(file.exists(manifest$source_fingerprints$path)) &&
    identical(unname(tools::md5sum(manifest$source_fingerprints$path)), manifest$source_fingerprints$md5))
  check("manuscript_current_commit_binding", identical(manifest$manuscript$local_commit,
    "386214537f8dac33967dbc7576053ab533f0e262") &&
    identical(manifest$manuscript$remote_commit, manifest$manuscript$local_commit) &&
    identical(manifest$manuscript$clean, TRUE))
  old <- register$historical_reference_snapshot
  check("historical_snapshot_source_label_preserved", identical(old$manuscript_commit,
    "df9e585fae98a6a0570388d68d17a64ac8117f4e") &&
    identical(register$design$manuscript_commit, manifest$manuscript$local_commit))
  check("reference_snapshot_parameter_equivalence", old$n_S==68L && old$r_L==28L && old$r_U==45L &&
    identical(old$experimental_prior,c(1,1)) && identical(old$control_prior,c(9,11)) &&
    identical(old$candidates,140:200) && near(old$eta_range,(90:99)/100,0) &&
    near(old$theta_U_range,seq.int(35L,60L,5L)/100,0) && old$theta_L==.1 &&
    old$alpha_star==.05 && old$kappa==.5 && old$rho_min==.1 && identical(old$cc_cap_rule,"M"))
  check("no_data_guards_zero_attempts", identical(guard$status,"passed") &&
    length(guard$attempted_forbidden_calls)==0L &&
    all(unlist(guard[c("random_variates_generated","patients_generated","reservoir_generations",
      "bootstrap_draws","complete_trial_executions","formal_calibration_executions",
      "formal_validation_executions")])==0L) && isTRUE(guard$RNG_state_reservation_only) &&
    isTRUE(guard$caller_RNG_restored_on_exit))
  check("critical_execution_functions_guarded", all(c("prepare_hybrid_calibration",
    "make_stage2_reservoir","generate_stage1_cohort","generate_stage2_baselines",
    "simulate_complete_trial","run_trial_batch","run_hybrid_calibration",
    "bootstrap_prototype_ate") %in% unlist(guard$execution_functions_guarded)))
  check("critical_random_primitives_guarded", all(c("rnorm","rbinom","runif","rbeta",
    "rchisq","rgamma","sample.int") %in% unlist(guard$stochastic_primitives_guarded)))
  expected_tasks <- 2L*2000L*length(p$shortlist_ids)
  check("all_requested_tasks_unexecuted", nrow(tasks)==expected_tasks &&
    manifest$requested_tasks==expected_tasks && !anyDuplicated(tasks$task_id) &&
    all(tasks$status=="reserved_not_started") && all(!tasks$result_available) &&
    all(tasks$R==2000L & tasks$B==1000L & tasks$B_boot==1000L) &&
    setequal(unique(tasks$candidate_id),p$shortlist_ids) &&
    all(tasks$candidate_id==tasks$rule_id) && all(table(tasks$candidate_id,tasks$scenario_id)==2000L))
  check("requested_task_bindings", all(tasks$rng_binding==paste(tasks$scenario_id,tasks$replicate_id,sep=":")) &&
    !anyDuplicated(paste(tasks$candidate_id,tasks$scenario_id,tasks$replicate_id,sep=":")) &&
    all(tasks$replicate_id>=1L & tasks$replicate_id<=2000L))
  check("resource_work_units_independent_arithmetic", resource$workload$requested_trial_tasks==expected_tasks &&
    resource$workload$requested_trial_tasks_cap==12000L &&
    resource$workload$planning_cohort_range$maximum==expected_tasks*1000L &&
    resource$workload$including_whole_analysis_fallback_attempt_range$maximum==expected_tasks*2000L &&
    resource$workload$shared_reservoirs_eager_preparation==4000L &&
    resource$workload$rows_per_reservoir==630L)
  check("resource_readiness_no_unsupported_launch", identical(resource$resource_readiness,"not_ready") &&
    resource$profile$workers==1L && identical(resource$profile$formal_launch_permitted,FALSE) &&
    length(resource$readiness_issues)>=3L &&
    is.null(resource$storage_table$storage_reserve_bytes) &&
    is.null(resource$cost_table$measured_formal_context_hash_seconds) &&
    identical(resource$cost_table$runtime_guarantee,FALSE))
  static <- resource$static_engine_assessment
  producer <- paste(readLines("R/calibration_production.R",warn=FALSE),collapse="\n")
  runner <- paste(readLines("R/simulation_replicates.R",warn=FALSE),collapse="\n")
  check("resource_static_launch_blockers", isTRUE(static$eagerly_prepares_all_scenario_replicate_reservoirs) &&
    isTRUE(static$hashes_full_production_context_per_trial) &&
    grepl("make_stage2_reservoir(capacity",producer,fixed=TRUE) &&
    grepl(".simulation_signature(batch$production_context)",runner,fixed=TRUE))
  b <- utils::read.csv(file.path(root,"MC_bounds_all_counts.csv"))
  check("all_2001_MC_counts", identical(as.integer(b$r),0:2000) && all(b$R==2000L) &&
    near(b$L,c(0,qbeta(.025,1:2000,2000-(1:2000)+1))) &&
    near(b$U,c(qbeta(.975,(0:1999)+1,2000-(0:1999)),1)))
  hashes <- readRDS(file.path(root,"completed_payload_md5.rds"))
  check("completed_payload_hashes", identical(unname(tools::md5sum(file.path(root,names(hashes)))),unname(hashes)))
  list(requested_tasks=expected_tasks,executed_tasks=0L,selected_candidate_id=NULL,
    readiness=manifest$readiness,launch_authorized=FALSE,source_files=nrow(manifest$source_fingerprints),
    resource_blockers=resource$readiness_issues)
}

# Execution is intentionally explicit at the end, after the saved schema exists.
# Root writes the filenames below before this deterministic verifier is called.
preparation_file <- file.path(root, "preparation.rds")
if (!file.exists(preparation_file)) stop("Saved preparation.rds is not ready; no source or trial engine was loaded.")
preparation <- readRDS(preparation_file)
preparation_result <- audit_preparation(preparation)
mc_result <- audit_mc()
schedule_file <- file.path(root, "rng_schedule.csv")
streams_result <- audit_streams(schedule_file)
bundle_result <- audit_bundle(preparation)
rng_after <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
  get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
} else NULL
check("independent_audit_RNG_unchanged", identical(rng_before, rng_after))
result <- list(schema = "batch12_independent_preflight_audit_v1",
  independent_of_design_loaders = TRUE, all_checks_passed = TRUE,
  preparation = preparation_result, Monte_Carlo = mc_result, RNG = streams_result,
  frozen_bundle = bundle_result,
  scientific_execution_counts = list(patients = 0L, bootstrap_draws = 0L,
    complete_trials = 0L, calibration = 0L, validation = 0L), checks = checks)
jsonlite::write_json(result, file.path(out, "independent_audit.json"), pretty = TRUE,
  auto_unbox = TRUE, null = "null", digits = NA)
cat("Independent audit passed:", length(checks), "checks; no random variates or trial generation.\n")
