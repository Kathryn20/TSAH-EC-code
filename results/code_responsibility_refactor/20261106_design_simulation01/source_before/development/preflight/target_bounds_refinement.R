# Purpose: refine only the predeclared lower bounds 121:139, U=160/180/200.
# Inputs: the previous immutable 32,000-cell PreP bank and source tsahec package.
# Outputs: complete mappings and exact M:M Binomial reference diagnostics.
# Sections 4.1/4.2 and Supplement S2; no DGP/trial/EC forecast/bootstrap calls.
source("development/preflight/target_bounds_comparison.R")

# Summarize the existing builder/screen output, retaining all pair aliases.
# Descriptive reference values are computed even when the original feasibility
# screen rejects a mapping; the original rejection status remains unchanged.
.bounds_refinement_describe <- function(object, cfg, q, ns) {
  L <- min(cfg$candidates); U <- max(cfg$candidates)
  range_id <- sprintf("L%03d_U%03d", L, U)
  xs <- seq.int(cfg$r_L + 1L, cfg$r_U - 1L)
  rows <- paths <- list()
  for (k in seq_len(nrow(object$aliases))) {
    alias <- object$aliases[k, ]
    map <- object$maps[[alias$pair_id]]$mapping
    M <- map$M
    screen <- object$screen$candidate_table[
      match(alias$candidate_id, object$screen$candidate_table$candidate_id), , drop = FALSE]
    row <- data.frame(range_id = range_id, L = L, U = U,
      range_role = "fine_lower_bound_comparison", eta = alias$eta, theta_U = alias$theta_U,
      pair_id = alias$pair_id, candidate_id = alias$candidate_id,
      mapping_vector_id = paste0("vector-", substr(ns$.target_rule_md5(list(x = xs, M = M)), 1L, 16L)),
      M_at_41 = M[match(41L, xs)],
      min_positive_M = if (any(M > 0L)) min(M[M > 0L]) else NA_integer_,
      max_M = max(M), mean_M_including_zeros = mean(M),
      positive_paths = sum(M > 0L), zero_paths = sum(M == 0L),
      floor_paths = sum(M == L), cap_paths = sum(M == U),
      min_positive_CC_floor = if (any(M > 0L)) min(ceiling(.10 * M[M > 0L])) else NA_integer_,
      pi1_max = screen$pi1_max, feasibility_pass = screen$feasible,
      reference_screen_pass = screen$reference_pass, screen_reason = screen$reason,
      reference_shortlist_rank_within_range = screen$shortlist_rank,
      test_only = TRUE, calibration_status = "not_calibrated", validation_status = "not_performed")
    for (scenario in c("H0", "H1")) {
      pj <- if (scenario == "H0") cfg$p0 else cfg$p1
      b <- dbinom(xs, cfg$n_S, pj)
      early <- pbinom(cfg$r_U - 1L, cfg$n_S, pj, lower.tail = FALSE)
      entry <- sum(b[M > 0L])
      values <- list(early_positive_probability = early,
        stage2_entry_probability = entry,
        continuation_M0_probability = sum(b[M == 0L]),
        post_continuation_futility_probability = sum(b[map$status == "post_continuation_futility"]),
        target_infeasible_probability = sum(b[map$status == "target_size_infeasible_within_grid"]),
        floor_probability = sum(b[M == L]), cap_probability = sum(b[M == U]),
        floor_given_stage2 = if (entry > 0) sum(b[M == L]) / entry else NA_real_,
        cap_given_stage2 = if (entry > 0) sum(b[M == U]) / entry else NA_real_,
        reference_pi_plus = early + sum(b * q[[if (scenario == "H0") "q_tilde_0" else "q_tilde_1"]][match(M, q$m)]),
        reference_expected_enrollment = cfg$n_S + 2 * sum(b * M))
      for (name in names(values)) row[[paste0(name, "_", scenario)]] <- values[[name]]
      stopifnot(values$reference_pi_plus >= early - 1e-12,
        values$reference_pi_plus <= early + entry + 1e-12,
        values$reference_expected_enrollment >= cfg$n_S,
        values$reference_expected_enrollment <= cfg$n_S + 2 * U * entry + 1e-10)
    }
    if (screen$feasible) {
      stopifnot(abs(row$reference_pi_plus_H0 - screen$pi_tilde_0) < 1e-12,
        abs(row$reference_pi_plus_H1 - screen$pi_tilde_1) < 1e-12,
        abs(row$reference_expected_enrollment_H1 - screen$reference_expected_enrollment) < 1e-10)
    }
    selected <- vapply(seq_along(xs), function(i) {
      grid <- object$maps[[alias$pair_id]]$path_results[[i]]$grid
      eligible <- grid$m[grid$PreP >= alias$theta_U]
      stopifnot(M[i] == if (length(eligible)) min(eligible) else 0L,
        abs(map$max_PreP[i] - max(grid$PreP)) < 1e-12)
      if (M[i] > 0L) grid$PreP[match(M[i], grid$m)] else NA_real_
    }, numeric(1))
    rows[[k]] <- row
    paths[[k]] <- cbind(row[rep(1L, length(xs)),
      c("range_id", "L", "U", "eta", "theta_U", "pair_id", "candidate_id", "mapping_vector_id")],
      map, selected_PreP = selected,
      minimum_CC_floor = ifelse(M > 0L, ceiling(.10 * M), NA_integer_),
      probability_H0 = dbinom(xs, cfg$n_S, cfg$p0),
      probability_H1 = dbinom(xs, cfg$n_S, cfg$p1))
  }
  list(summary = do.call(rbind, rows), mappings = do.call(rbind, paths))
}

run_target_bounds_refinement <- function(output_dir = NULL,
    prior_audit = "results/target_bounds_comparison/20261105_all60_L20_140_U160_200",
    package_library = "results/package_smoke/20261103_local01/library") {
  .libPaths(c(normalizePath(package_library, mustWork = TRUE), .libPaths()))
  ns <- asNamespace("tsahec")
  prior_audit <- normalizePath(prior_audit, mustWork = TRUE)
  if (is.null(output_dir)) {
    root <- "results/target_bounds_refinement"
    dir.create(root, recursive = TRUE, showWarnings = FALSE)
    output_dir <- tempfile("L121_139_", tmpdir = root)
  }
  stopifnot(!dir.exists(output_dir), dir.create(output_dir, recursive = TRUE))
  out <- normalizePath(output_dir, mustWork = TRUE)
  cat("Output directory:", out, "\n")
  start <- proc.time()[["elapsed"]]
  rng_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  bank <- readRDS(file.path(prior_audit, "prep_bank.rds"))
  cfg <- ns$.calibration_search_config(bank$config)
  stopifnot(identical(bank$x, 29:44), identical(bank$m, 1:200),
    identical(bank$eta, (90:99) / 100), identical(cfg$theta_U_grid, seq.int(35L, 60L, 5L) / 100),
    length(bank$PreP) == 32000L, all(is.finite(bank$PreP)),
    all(bank$PreP >= 0 & bank$PreP <= 1), cfg$n_S == 68L,
    cfg$r_L == 28L, cfg$r_U == 45L, identical(cfg$experimental_prior, c(1, 1)),
    identical(cfg$control_prior, c(9, 11)), cfg$theta_L == .10,
    cfg$p0 == .45, cfg$p1 == .60, cfg$alpha_star == .05,
    cfg$reference_c0 == .10, cfg$reference_c1 == .80)
  ranges <- expand.grid(L = 121:139, U = c(160L, 180L, 200L), KEEP.OUT.ATTRS = FALSE)
  ranges$range_id <- sprintf("L%03d_U%03d", ranges$L, ranges$U)
  ranges$role <- "fine_lower_bound_comparison"
  stopifnot(nrow(ranges) == 57L)
  sources <- c("development/preflight/target_bounds_refinement.R",
    "development/preflight/target_bounds_comparison.R",
    file.path(prior_audit, c("comparison_plan.json", "completion.json", "prep_bank.rds",
      "prep_bank.csv", "reference_q.csv", "bounds_pair_comparison.csv", "complete_mappings.csv")),
    list.files(file.path(find.package("tsahec"), "source"), pattern = "\\.R$", full.names = TRUE))
  stopifnot(all(file.exists(sources)))
  fingerprints <- data.frame(path = normalizePath(sources), md5 = unname(tools::md5sum(sources)))
  write.csv(fingerprints, file.path(out, "input_fingerprints.csv"), row.names = FALSE)
  write.csv(ranges, file.path(out, "range_manifest.csv"), row.names = FALSE)
  original_plan <- jsonlite::read_json(file.path(prior_audit, "comparison_plan.json"))
  plan <- list(purpose = "fine_lower_bound_planning_reference_check", ranges = ranges,
    config = cfg, prior_audit = prior_audit, reused_PreP_cells = 32000L, new_PreP_cells = 0L,
    range_count = 57L, pair_grid_combinations = 3420L, complete_mapping_rows = 54720L,
    endpoint_policy = "120 and 140 are copied from the previous audit, not recomputed new ranges.",
    implementation_rule_source = original_plan$implementation_rule_source,
    manuscript_checkout_reviewed_in_prior_task = original_plan$manuscript_checkout_commit,
    selected_design = NULL, test_only = TRUE, calibration_status = "not_calibrated",
    validation_status = "not_performed", patients_generated = 0L, stage2_executions = 0L,
    bootstrap_executions = 0L, formal_calibration_executions = 0L,
    formal_validation_executions = 0L, R_version = R.version.string,
    package_version = as.character(packageVersion("tsahec")))
  saveRDS(plan, file.path(out, "refinement_plan.rds"))
  jsonlite::write_json(plan, file.path(out, "refinement_plan.json"), pretty = TRUE,
    auto_unbox = TRUE, null = "null")
  stopifnot(file.copy("development/preflight/target_bounds_refinement.R", file.path(out, "executed_script.R")),
    file.copy("development/preflight/target_bounds_comparison.R", file.path(out, "reused_bounds_helpers.R")))
  tryCatch({
    # Reuse the saved reference kernels; independently verify them against the
    # existing package, without recalculating any PoP or predictive bank cell.
    q <- read.csv(file.path(prior_audit, "reference_q.csv"))
    stopifnot(identical(q$m, 0:200), all(is.finite(q$q_tilde_0)), all(is.finite(q$q_tilde_1)))
    reference_errors <- c(
      q$q_tilde_0 - vapply(q$m, ns$exact_reference_probability, numeric(1),
        p_e = cfg$p0, p_c = cfg$p0, alpha_star = cfg$alpha_star),
      q$q_tilde_1 - vapply(q$m, ns$exact_reference_probability, numeric(1),
        p_e = cfg$p1, p_c = cfg$p0, alpha_star = cfg$alpha_star))
    stopifnot(max(abs(reference_errors)) < 1e-12)
    write.csv(q, file.path(out, "reference_q.csv"), row.names = FALSE)
    builders <- .bounds_lookup_builders(ns, bank$PreP, bank$x, bank$m, bank$eta, cfg)
    rows <- paths <- objects <- list()
    for (i in seq_len(nrow(ranges))) {
      rcfg <- cfg
      rcfg$candidates <- seq.int(ranges$L[i], ranges$U[i])
      rcfg <- ns$.calibration_search_config(rcfg)
      object <- .bounds_prepare_range(rcfg, builders, ns)
      described <- .bounds_refinement_describe(object, rcfg, q, ns)
      rows[[i]] <- described$summary; paths[[i]] <- described$mappings
      objects[[ranges$range_id[i]]] <- object
      cat("Completed range", i, "/57:", ranges$L[i], "to", ranges$U[i],
        "reference-pass pairs", sum(described$summary$reference_screen_pass), "\n")
      flush.console()
    }
    summary <- do.call(rbind, rows); rownames(summary) <- NULL
    mappings <- do.call(rbind, paths); rownames(mappings) <- NULL
    stopifnot(nrow(summary) == 3420L, nrow(mappings) == 54720L)
    write.csv(summary, file.path(out, "bounds_pair_comparison.csv"), row.names = FALSE)
    write.csv(mappings, file.path(out, "complete_mappings.csv"), row.names = FALSE)
    saveRDS(objects, file.path(out, "range_objects.rds"))
    old_summary <- read.csv(file.path(prior_audit, "bounds_pair_comparison.csv"))
    old_mappings <- read.csv(file.path(prior_audit, "complete_mappings.csv"))
    endpoints <- old_summary[old_summary$L %in% c(120L, 140L), ]
    endpoint_maps <- old_mappings[old_mappings$L %in% c(120L, 140L), ]
    endpoints$artifact_origin <- "reused_prior_bounds_audit"
    endpoint_maps$artifact_origin <- "reused_prior_bounds_audit"
    stopifnot(nrow(endpoints) == 360L, nrow(endpoint_maps) == 5760L)
    write.csv(endpoints, file.path(out, "reused_endpoint_comparison.csv"), row.names = FALSE)
    write.csv(endpoint_maps, file.path(out, "reused_endpoint_mappings.csv"), row.names = FALSE)
    all_summary <- rbind(cbind(summary, artifact_origin = "new_fine_bounds_mapping"), endpoints)
    range_summary <- do.call(rbind, lapply(split(all_summary, all_summary$range_id), function(d) {
      survivors <- d[d$reference_screen_pass & !duplicated(d$candidate_id), ]
      top <- survivors[order(survivors$reference_expected_enrollment_H1,
        -survivors$reference_pi_plus_H1, survivors$max_M,
        survivors$mean_M_including_zeros, survivors$eta, survivors$theta_U), ]
      maximum <- d[which.max(d$reference_pi_plus_H1), ]
      data.frame(L = d$L[1L], U = d$U[1L], artifact_origin = d$artifact_origin[1L],
        reference_pass_pairs = sum(d$reference_screen_pass), reference_pass_unique = nrow(survivors),
        maximum_reference_pi1 = maximum$reference_pi_plus_H1,
        maximum_pi1_eta = maximum$eta, maximum_pi1_theta_U = maximum$theta_U,
        reference_rank1_eta = if (nrow(top)) top$eta[1L] else NA_real_,
        reference_rank1_theta_U = if (nrow(top)) top$theta_U[1L] else NA_real_,
        reference_rank1_M41 = if (nrow(top)) top$M_at_41[1L] else NA_integer_,
        reference_rank1_pi0 = if (nrow(top)) top$reference_pi_plus_H0[1L] else NA_real_,
        reference_rank1_pi1 = if (nrow(top)) top$reference_pi_plus_H1[1L] else NA_real_,
        reference_rank1_enrollment_H1 = if (nrow(top)) top$reference_expected_enrollment_H1[1L] else NA_real_,
        reference_rank1_vector = if (nrow(top)) top$mapping_vector_id[1L] else NA_character_)
    }))
    range_summary <- range_summary[order(range_summary$L, range_summary$U), ]
    write.csv(range_summary, file.path(out, "bounds_range_summary_with_endpoints.csv"), row.names = FALSE)
    write.csv(summary[summary$eta == .93 & summary$theta_U == .45, ],
      file.path(out, "eta093_theta045_comparison.csv"), row.names = FALSE)
    first_pass <- do.call(rbind, lapply(split(all_summary,
      interaction(all_summary$eta, all_summary$theta_U, all_summary$U, drop = TRUE)), function(d) {
      pass <- sort(d$L[d$reference_screen_pass])
      data.frame(eta = d$eta[1L], theta_U = d$theta_U[1L], U = d$U[1L],
        first_reference_pass_L_within_120_140 = if (length(pass)) min(pass) else NA_integer_,
        passing_floors = paste(pass, collapse = ";"),
        reference_pass_is_upward_closed_in_tested_set = if (length(pass)) {
          all(d$reference_screen_pass[d$L >= min(pass)])
        } else NA)
    }))
    first_pass <- first_pass[order(first_pass$eta, first_pass$theta_U, first_pass$U), ]
    write.csv(first_pass, file.path(out, "threshold_pair_reference_pass_floors.csv"), row.names = FALSE)
    stopifnot(identical(fingerprints$md5, unname(tools::md5sum(sources))))
    rng_after <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
    stopifnot(identical(rng_before, rng_after))
    checks <- data.frame(check = c("all_3420_pairs_and_54720_rows", "all_actual_within_grid_minima",
      "reference_kernel_reuse_matches_existing_implementation", "reference_screen_and_descriptive_metrics_agree",
      "original_bank_and_source_inputs_unchanged", "no_R_random_state_created_or_changed",
      "endpoints_reused_separately_360_pairs_5760_paths"), passed = TRUE)
    write.csv(checks, file.path(out, "checks.csv"), row.names = FALSE)
    completion <- list(status = "completed", range_count = 57L, threshold_pairs = 60L,
      pair_grid_combinations = nrow(summary), complete_mapping_rows = nrow(mappings),
      reused_endpoint_pairs = 360L, reused_endpoint_paths = 5760L,
      reused_PreP_cells = 32000L, new_PreP_cells = 0L,
      total_seconds = proc.time()[["elapsed"]] - start,
      software_errors = 0L, patients_generated = 0L, complete_trial_executions = 0L,
      stage2_executions = 0L, bootstrap_executions = 0L, formal_calibration_executions = 0L,
      formal_validation_executions = 0L, selected_design = NULL,
      qualification = "Deterministic planning/reference only; not a final lower bound or hybrid qualification.")
    jsonlite::write_json(completion, file.path(out, "completion.json"), pretty = TRUE,
      auto_unbox = TRUE, null = "null")
    print(range_summary, row.names = FALSE)
    cat("PASS: fine lower-bound check complete; new PreP/trials/bootstrap = 0/0/0.\n")
    invisible(out)
  }, error = function(error) {
    saveRDS(list(config = cfg, ranges = ranges, error = conditionMessage(error),
      elapsed = proc.time()[["elapsed"]] - start), file.path(out, "failure_snapshot.rds"))
    stop(error)
  })
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) stop("Supply at most one new output directory.")
  run_target_bounds_refinement(if (length(args)) args[[1L]] else NULL)
}
