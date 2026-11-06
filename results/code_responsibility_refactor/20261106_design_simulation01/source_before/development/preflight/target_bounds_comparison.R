# Purpose: deterministic planning/reference comparison of prespecified M bounds.
# Inputs: the saved eta=.93 bank, installed tsahec, and historical 60 mappings.
# Outputs: complete mappings, weighted diagnostics, reference probabilities and
# M:M enrollment. Section 4.1/4.2 and Supplement S2; not hybrid calibration.
# This isolated entry does not call DGP, trial, prediction, or bootstrap runners.

.bounds_lookup_builders <- function(ns, prep, xs, ms, etas, config) {
  scope <- new.env(parent = ns)
  scope$predictive_probability <- function(n_S, x, m, control_prior, eta,
                                          experimental_prior = c(1, 1)) {
    stopifnot(n_S == config$n_S,
              identical(control_prior, config$control_prior),
              identical(experimental_prior, config$experimental_prior))
    index <- c(match(x, xs), match(m, ms), match(eta, etas))
    stopifnot(!anyNA(index))
    value <- prep[index[1L], index[2L], index[3L]]
    stopifnot(length(value) == 1L, is.finite(value))
    value
  }
  for (name in c("select_target_size", "build_target_map", "build_design_target_map")) {
    fun <- get(name, envir = ns)
    environment(fun) <- scope
    assign(name, fun, envir = scope)
  }
  scope
}

# Use the existing complete-map builder, frozen-map checks and reference screen.
# This adapter only shares exact PreP cells and retains aliases within each grid.
.bounds_prepare_range <- function(cfg, builders, ns) {
  pairs <- expand.grid(eta = cfg$eta_grid, theta_U = cfg$theta_U_grid,
                       KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  pairs <- pairs[order(pairs$eta, pairs$theta_U), , drop = FALSE]
  rownames(pairs) <- NULL
  pairs$pair_id <- sprintf("pair-%03d", seq_len(nrow(pairs)))
  fixed <- cfg[setdiff(names(cfg), c("eta_grid", "theta_U_grid"))]
  maps <- list(); candidates <- list(); ids <- character(nrow(pairs))
  for (i in seq_len(nrow(pairs))) {
    args <- c(cfg[c("n_S", "r_L", "r_U", "experimental_prior", "control_prior",
                    "theta_L", "candidates")],
              list(eta = pairs$eta[i], theta_U = pairs$theta_U[i]))
    map <- do.call(builders$build_design_target_map, args)
    ns$.validate_target_map_payload(map)
    id <- paste0("candidate-", substr(ns$.target_rule_md5(list(fixed = fixed,
      x = map$mapping$x, M = as.integer(map$mapping$M))), 1L, 16L))
    ids[i] <- id
    maps[[pairs$pair_id[i]]] <- map
    if (is.null(candidates[[id]])) {
      candidates[[id]] <- list(candidate_id = id,
        target_rule = ns$freeze_target_map(map, cfg$manuscript_commit, id),
        eta = pairs$eta[i], theta_U = pairs$theta_U[i], aliases = NULL,
        grid_scope = cfg$grid_scope, calibration_status = "not_calibrated")
    }
  }
  aliases <- pairs
  aliases$candidate_id <- ids
  for (id in names(candidates)) {
    candidates[[id]]$aliases <- aliases[aliases$candidate_id == id, , drop = FALSE]
    rownames(candidates[[id]]$aliases) <- NULL
  }
  screened <- ns$screen_calibration_mappings(candidates, cfg)
  list(config = cfg, maps = maps, aliases = aliases, candidates = candidates,
       screen = screened)
}

run_target_bounds_comparison <- function(output_dir = NULL,
    prior_audit = "results/target_lower_bound_check/eta093_theta045_1a873743cc1b",
    package_library = "results/package_smoke/20261103_local01/library") {
  .libPaths(c(normalizePath(package_library, mustWork = TRUE), .libPaths()))
  ns <- asNamespace("tsahec")
  prior_audit <- normalizePath(prior_audit, mustWork = TRUE)
  root <- "results/target_bounds_comparison"
  if (is.null(output_dir)) {
    dir.create(root, recursive = TRUE, showWarnings = FALSE)
    output_dir <- tempfile("all60_", tmpdir = root)
  }
  stopifnot(!dir.exists(output_dir), dir.create(output_dir, recursive = TRUE))
  out <- normalizePath(output_dir, mustWork = TRUE)
  rng_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) {
    get(".Random.seed", .GlobalEnv)
  } else NULL
  start <- proc.time()[["elapsed"]]
  cat("Output directory:", out, "\n")

  original <- readRDS(file.path(prior_audit, "planning_preparation_1_200.rds"))
  ns$validate_calibration_preparation(original)
  cfg <- original$config
  stopifnot(cfg$n_S == 68L, cfg$r_L == 28L, cfg$r_U == 45L,
            identical(cfg$candidates, 1:200), cfg$eta_grid == .93,
            cfg$theta_U_grid == .45, identical(cfg$experimental_prior, c(1, 1)),
            identical(cfg$control_prior, c(9, 11)), cfg$theta_L == .10,
            cfg$p0 == .45, cfg$p1 == .60, cfg$alpha_star == .05,
            cfg$reference_c0 == .10, cfg$reference_c1 == .80)
  cfg$eta_grid <- (90:99) / 100
  cfg$theta_U_grid <- seq.int(35L, 60L, by = 5L) / 100
  cfg <- ns$.calibration_search_config(cfg)
  xs <- seq.int(cfg$r_L + 1L, cfg$r_U - 1L)
  ms <- 1:200
  etas <- cfg$eta_grid
  ranges <- expand.grid(L = seq.int(20L, 140L, by = 20L),
                        U = c(160L, 180L, 200L), KEEP.OUT.ATTRS = FALSE)
  ranges <- rbind(data.frame(L = 1L, U = 200L), ranges)
  ranges$range_id <- sprintf("L%03d_U%03d", ranges$L, ranges$U)
  ranges$role <- ifelse(ranges$L == 1L, "diagnostic_reference", "bounds_comparison")
  stopifnot(nrow(ranges) == 22L, all(ranges$L <= ranges$U))
  history <- "results/batch12_preflight/20261027_batch12/all_60_complete_mappings.csv"
  script_path <- "development/preflight/target_bounds_comparison.R"
  manuscript <- "/Users/yixinkang/Documents/TSAH-EC manuscript revision/section4_2_revision_20261026"
  manuscript_commit <- system2("git", c("-C", shQuote(manuscript), "rev-parse", "HEAD"), stdout = TRUE)
  input_files <- c(script_path, "scripts/package/run_simulation_aim2.R", history,
    file.path(prior_audit, c("prep_bank.csv", "planning_preparation_1_200.rds")),
    file.path(find.package("tsahec"), "source",
              c("planning_helpers.R", "design_target_size.R", "calibration_contract.R")),
    file.path(manuscript, "template.tex"))
  stopifnot(all(file.exists(input_files)), length(manuscript_commit) == 1L)
  inputs <- data.frame(path = normalizePath(input_files),
                      md5 = unname(tools::md5sum(input_files)))
  write.csv(inputs, file.path(out, "input_fingerprints.csv"), row.names = FALSE)
  write.csv(ranges, file.path(out, "range_manifest.csv"), row.names = FALSE)
  plan <- list(purpose = "deterministic_M_bounds_planning_reference_comparison",
    test_only = TRUE, selected_design = NULL, calibration_status = "not_calibrated",
    validation_status = "not_performed", config = cfg, ranges = ranges,
    mapping_count_before_deduplication = 1320L, mapping_rows = 21120L,
    reused_PreP_cells = 3200L, new_PreP_cells = 28800L,
    implementation_rule_source = original$config$manuscript_commit,
    manuscript_checkout_commit = manuscript_commit,
    source_policy = "Keep the reused bank's original provenance; record current checkout separately.",
    reference_enrollment_definition = "n_S + 2 sum_x Binomial(x;n_S,p_j) M(x); no EC",
    patient_generation = 0L, stage2_executions = 0L, bootstrap_executions = 0L,
    formal_calibration_executions = 0L, formal_validation_executions = 0L,
    R_version = R.version.string, package_version = as.character(packageVersion("tsahec")))
  saveRDS(plan, file.path(out, "comparison_plan.rds"))
  jsonlite::write_json(plan, file.path(out, "comparison_plan.json"),
                       pretty = TRUE, auto_unbox = TRUE, null = "null")
  stopifnot(file.copy(script_path, file.path(out, "executed_script.R")))
  checks <- list()
  add_check <- function(name, value) {
    stopifnot(isTRUE(value))
    checks[[length(checks) + 1L]] <<- data.frame(check = name, passed = TRUE)
  }
  tryCatch({
    prep <- array(NA_real_, dim = c(length(xs), length(ms), length(etas)),
                  dimnames = list(x = xs, m = ms, eta = etas))
    old_map <- original$pair_mappings[[1L]]
    h93 <- match(.93, etas)
    for (i in seq_along(xs)) prep[i, , h93] <- old_map$path_results[[i]]$grid$PreP
    old_csv <- read.csv(file.path(prior_audit, "prep_bank.csv"))
    old_values <- prep[cbind(match(old_csv$x, xs), match(old_csv$m, ms), h93)]
    add_check("reuse_all_3200_saved_eta093_cells", nrow(old_csv) == 3200L &&
      max(abs(old_csv$PreP - old_values)) < 1e-12)

    runner <- new.env(parent = globalenv())
    sys.source("scripts/package/run_simulation_aim2.R", runner)
    missing_cfg <- cfg
    missing_cfg$eta_grid <- etas[etas != .93]
    missing_cfg$theta_U_grid <- .45
    t <- proc.time()[["elapsed"]]
    cat("Computing only the nine missing eta layers...\n"); flush.console()
    missing <- runner$.aim2_local_candidates(missing_cfg)
    ns$validate_calibration_preparation(missing)
    for (k in seq_len(nrow(missing$aliases))) {
      h <- match(missing$aliases$eta[k], etas)
      map <- missing$pair_mappings[[missing$aliases$pair_id[k]]]
      for (i in seq_along(xs)) prep[i, , h] <- map$path_results[[i]]$grid$PreP
    }
    bank_seconds <- proc.time()[["elapsed"]] - t
    add_check("complete_32000_finite_PreP_cells", length(prep) == 32000L &&
      all(is.finite(prep)) && all(prep >= 0 & prep <= 1))
    saveRDS(list(PreP = prep, x = xs, m = ms, eta = etas,
                 config = cfg, original_eta093_audit = prior_audit),
            file.path(out, "prep_bank.rds"))
    bank <- expand.grid(x = xs, m = ms, eta = etas, KEEP.OUT.ATTRS = FALSE)
    bank$PreP <- as.vector(prep)
    bank$origin <- ifelse(bank$eta == .93, "reused_saved_eta093", "new_exact_enumeration")
    write.csv(bank, file.path(out, "prep_bank.csv"), row.names = FALSE)
    cat("PreP bank complete; seconds:", bank_seconds, "\n"); flush.console()

    # Compute the exact no-EC reference kernels once for all possible targets.
    q <- data.frame(m = 0:200,
      q_tilde_0 = vapply(0:200, ns$exact_reference_probability, numeric(1),
        p_e = cfg$p0, p_c = cfg$p0, alpha_star = cfg$alpha_star),
      q_tilde_1 = vapply(0:200, ns$exact_reference_probability, numeric(1),
        p_e = cfg$p1, p_c = cfg$p0, alpha_star = cfg$alpha_star))
    add_check("reference_m0_and_m1_identities", q$q_tilde_0[1L] == 0 &&
      q$q_tilde_1[1L] == 0 && abs(q$q_tilde_0[2L] - .2475) < 1e-12 &&
      abs(q$q_tilde_1[2L] - .33) < 1e-12)
    write.csv(q, file.path(out, "reference_q.csv"), row.names = FALSE)
    builders <- .bounds_lookup_builders(ns, prep, xs, ms, etas, cfg)
    pair_rows <- list(); path_rows <- list(); range_objects <- list()
    early <- c(H0 = pbinom(cfg$r_U - 1L, cfg$n_S, cfg$p0, lower.tail = FALSE),
               H1 = pbinom(cfg$r_U - 1L, cfg$n_S, cfg$p1, lower.tail = FALSE))
    masses <- list(H0 = dbinom(xs, cfg$n_S, cfg$p0), H1 = dbinom(xs, cfg$n_S, cfg$p1))
    mapping_start <- proc.time()[["elapsed"]]
    for (j in seq_len(nrow(ranges))) {
      L <- ranges$L[j]; U <- ranges$U[j]; range_id <- ranges$range_id[j]
      rcfg <- cfg
      rcfg$candidates <- seq.int(L, U)
      rcfg <- ns$.calibration_search_config(rcfg)
      object <- .bounds_prepare_range(rcfg, builders, ns)
      range_objects[[range_id]] <- object
      for (k in seq_len(nrow(object$aliases))) {
        alias <- object$aliases[k, ]
        map <- object$maps[[alias$pair_id]]$mapping
        screen <- object$screen$candidate_table[
          match(alias$candidate_id, object$screen$candidate_table$candidate_id), , drop = FALSE]
        M <- map$M
        ix <- match(M, q$m)
        vector_id <- paste0("vector-", substr(ns$.target_rule_md5(list(x = xs, M = M)), 1L, 16L))
        row <- data.frame(range_id = range_id, L = L, U = U,
          range_role = ranges$role[j], eta = alias$eta, theta_U = alias$theta_U,
          pair_id = alias$pair_id, candidate_id = alias$candidate_id,
          mapping_vector_id = vector_id, M_at_41 = M[match(41L, xs)],
          min_positive_M = if (any(M > 0L)) min(M[M > 0L]) else NA_integer_,
          max_M = max(M), mean_M_including_zeros = mean(M),
          positive_paths = sum(M > 0L), zero_paths = sum(M == 0L),
          floor_paths = sum(M == L), cap_paths = sum(M == U),
          min_positive_CC_floor = if (any(M > 0L)) min(ceiling(.10 * M[M > 0L])) else NA_integer_,
          pi1_max = screen$pi1_max, feasibility_pass = screen$feasible,
          reference_screen_pass = screen$reference_pass, screen_reason = screen$reason,
          reference_shortlist_rank_within_range = screen$shortlist_rank,
          test_only = TRUE, calibration_status = "not_calibrated",
          validation_status = "not_performed")
        for (scenario in c("H0", "H1")) {
          b <- masses[[scenario]]
          entry <- sum(b[M > 0L])
          pi_ref <- early[[scenario]] + sum(b * q[[paste0("q_tilde_", if (scenario == "H0") 0 else 1)]][ix])
          enrollment <- cfg$n_S + 2 * sum(b * M)
          row[[paste0("early_positive_probability_", scenario)]] <- early[[scenario]]
          row[[paste0("stage2_entry_probability_", scenario)]] <- entry
          row[[paste0("continuation_M0_probability_", scenario)]] <- sum(b[M == 0L])
          row[[paste0("post_continuation_futility_probability_", scenario)]] <-
            sum(b[map$status == "post_continuation_futility"])
          row[[paste0("target_infeasible_probability_", scenario)]] <-
            sum(b[map$status == "target_size_infeasible_within_grid"])
          row[[paste0("floor_probability_", scenario)]] <- sum(b[M == L])
          row[[paste0("cap_probability_", scenario)]] <- sum(b[M == U])
          row[[paste0("floor_given_stage2_", scenario)]] <- if (entry > 0) sum(b[M == L]) / entry else NA_real_
          row[[paste0("cap_given_stage2_", scenario)]] <- if (entry > 0) sum(b[M == U]) / entry else NA_real_
          row[[paste0("reference_pi_plus_", scenario)]] <- pi_ref
          row[[paste0("reference_expected_enrollment_", scenario)]] <- enrollment
          stopifnot(pi_ref >= early[[scenario]] - 1e-12,
            pi_ref <= early[[scenario]] + entry + 1e-12,
            enrollment >= cfg$n_S, enrollment <= cfg$n_S + 2 * U * entry + 1e-10)
        }
        if (screen$feasible) {
          stopifnot(abs(row$reference_pi_plus_H0 - screen$pi_tilde_0) < 1e-12,
                    abs(row$reference_pi_plus_H1 - screen$pi_tilde_1) < 1e-12,
                    abs(row$reference_expected_enrollment_H1 - screen$reference_expected_enrollment) < 1e-10)
        }
        pair_rows[[length(pair_rows) + 1L]] <- row
        grid <- seq.int(L, U)
        selected_PreP <- rep(NA_real_, length(xs))
        for (i in seq_along(xs)) {
          values <- prep[i, grid, match(alias$eta, etas)]
          eligible <- grid[values >= alias$theta_U]
          expected <- if (length(eligible)) min(eligible) else 0L
          stopifnot(M[i] == expected, abs(map$max_PreP[i] - max(values)) < 1e-12)
          if (M[i] > 0L) selected_PreP[i] <- prep[i, M[i], match(alias$eta, etas)]
        }
        path_rows[[length(path_rows) + 1L]] <- cbind(
          row[rep(1L, length(xs)), c("range_id", "L", "U", "eta", "theta_U", "pair_id",
                                   "candidate_id", "mapping_vector_id")],
          map, selected_PreP = selected_PreP,
          minimum_CC_floor = ifelse(M > 0L, ceiling(.10 * M), NA_integer_),
          probability_H0 = masses$H0, probability_H1 = masses$H1)
      }
      cat("Completed range", j, "/22:", L, "to", U,
          "unique mappings", length(object$candidates), "\n"); flush.console()
    }
    mapping_seconds <- proc.time()[["elapsed"]] - mapping_start
    summary <- do.call(rbind, pair_rows); rownames(summary) <- NULL
    mappings <- do.call(rbind, path_rows); rownames(mappings) <- NULL
    add_check("all_1320_pairs_and_21120_mapping_rows", nrow(summary) == 1320L && nrow(mappings) == 21120L)
    add_check("every_selection_is_the_actual_within_grid_minimum", TRUE)
    add_check("existing_reference_screen_and_diagnostics_agree", TRUE)

    historical <- read.csv(history)
    current <- mappings[mappings$L == 140L & mappings$U == 200L, ]
    key <- function(d) paste(round(100 * d$eta), round(100 * d$theta_U), d$x, sep = ":")
    h <- match(key(current), key(historical))
    stopifnot(!anyNA(h), !anyDuplicated(h), nrow(current) == 960L)
    add_check("all_960_historical_mapping_rows_regress", all(current$M == historical$M[h]) &&
      all(current$status == historical$status[h]) &&
      max(abs(current$max_PreP - historical$max_PreP[h])) < 1e-12)
    for (L in seq.int(20L, 140L, by = 20L)) {
      a <- mappings[mappings$L == L & mappings$U == 160L, ]
      b <- mappings[mappings$L == L & mappings$U == 180L, ]
      c <- mappings[mappings$L == L & mappings$U == 200L, ]
      stopifnot(identical(key(a), key(b)), identical(key(b), key(c)),
                all(b$M[a$M > 0L] == a$M[a$M > 0L]),
                all(c$M[b$M > 0L] == b$M[b$M > 0L]))
    }
    add_check("increasing_U_preserves_every_previous_positive_target", TRUE)
    # Direct original-kernel checks across all ten eta layers and boundary sizes.
    direct <- data.frame(eta = etas,
      x = rep(c(35L, 41L, 43L, 44L, 36L), length.out = length(etas)),
      m = c(1L, 8L, 20L, 40L, 60L, 80L, 100L, 127L, 160L, 200L))
    direct$bank <- mapply(function(eta, x, m) prep[match(x, xs), m, match(eta, etas)],
                          direct$eta, direct$x, direct$m)
    direct$original_kernel <- mapply(function(eta, x, m) ns$predictive_probability(
      cfg$n_S, x, m, cfg$control_prior, eta, cfg$experimental_prior),
      direct$eta, direct$x, direct$m)
    direct$absolute_error <- abs(direct$bank - direct$original_kernel)
    add_check("ten_eta_original_probability_kernel_spot_checks", max(direct$absolute_error) < 1e-12)
    write.csv(direct, file.path(out, "direct_kernel_checks.csv"), row.names = FALSE)

    range_summary <- do.call(rbind, lapply(split(summary, summary$range_id), function(d) {
      survivors <- d[d$reference_screen_pass, ]
      unique_survivors <- survivors[!duplicated(survivors$candidate_id), ]
      top <- unique_survivors[order(unique_survivors$reference_expected_enrollment_H1,
        -unique_survivors$reference_pi_plus_H1, unique_survivors$max_M,
        unique_survivors$mean_M_including_zeros, unique_survivors$eta,
        unique_survivors$theta_U), , drop = FALSE]
      data.frame(range_id = d$range_id[1L], L = d$L[1L], U = d$U[1L],
        threshold_pairs = nrow(d), unique_mappings = length(unique(d$candidate_id)),
        reference_pass_pairs = nrow(survivors), reference_pass_unique = nrow(unique_survivors),
        min_M41_all_pairs = min(d$M_at_41), max_M41_all_pairs = max(d$M_at_41),
        min_M41_reference_pass = if (nrow(top)) min(top$M_at_41) else NA_integer_,
        max_M41_reference_pass = if (nrow(top)) max(top$M_at_41) else NA_integer_,
        reference_rank1_eta = if (nrow(top)) top$eta[1L] else NA_real_,
        reference_rank1_theta_U = if (nrow(top)) top$theta_U[1L] else NA_real_,
        reference_rank1_M41 = if (nrow(top)) top$M_at_41[1L] else NA_integer_,
        reference_rank1_pi0 = if (nrow(top)) top$reference_pi_plus_H0[1L] else NA_real_,
        reference_rank1_pi1 = if (nrow(top)) top$reference_pi_plus_H1[1L] else NA_real_,
        reference_rank1_enrollment_H1 = if (nrow(top)) top$reference_expected_enrollment_H1[1L] else NA_real_)
    }))
    range_summary <- range_summary[order(range_summary$L, range_summary$U), ]
    upper_comparison <- do.call(rbind, lapply(seq_len(nrow(summary)), function(i) {
      a <- summary[i, ]
      if (a$L == 1L || a$U == 200L) return(NULL)
      b <- summary[summary$L == a$L & summary$U == 200L &
        summary$eta == a$eta & summary$theta_U == a$theta_U, ]
      ma <- mappings[mappings$range_id == a$range_id & mappings$pair_id == a$pair_id, ]
      mb <- mappings[mappings$range_id == b$range_id & mappings$pair_id == b$pair_id, ]
      changed <- ma$M != mb$M
      data.frame(L = a$L, U = a$U, eta = a$eta, theta_U = a$theta_U,
        changed_paths_vs_U200 = sum(changed),
        changed_probability_H0 = sum(ma$probability_H0[changed]),
        changed_probability_H1 = sum(ma$probability_H1[changed]),
        entry_loss_H1 = b$stage2_entry_probability_H1 - a$stage2_entry_probability_H1,
        reference_pi1_difference = a$reference_pi_plus_H1 - b$reference_pi_plus_H1,
        reference_enrollment_H1_difference = a$reference_expected_enrollment_H1 - b$reference_expected_enrollment_H1,
        reference_pass = a$reference_screen_pass, reference_pass_U200 = b$reference_screen_pass)
    }))
    write.csv(summary, file.path(out, "bounds_pair_comparison.csv"), row.names = FALSE)
    write.csv(mappings, file.path(out, "complete_mappings.csv"), row.names = FALSE)
    write.csv(range_summary, file.path(out, "bounds_range_summary.csv"), row.names = FALSE)
    write.csv(summary[summary$eta == .93 & summary$theta_U == .45, ],
              file.path(out, "eta093_theta045_comparison.csv"), row.names = FALSE)
    write.csv(upper_comparison, file.path(out, "upper_bound_comparison.csv"), row.names = FALSE)
    saveRDS(range_objects, file.path(out, "range_objects.rds"))
    add_check("input_files_unchanged", identical(inputs$md5, unname(tools::md5sum(input_files))))
    rng_after <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
    add_check("no_R_random_state_created_or_changed", identical(rng_before, rng_after))
    write.csv(do.call(rbind, checks), file.path(out, "checks.csv"), row.names = FALSE)
    completion <- list(status = "completed", range_count = 22L, threshold_pairs = 60L,
      pair_grid_combinations = nrow(summary), complete_mapping_rows = nrow(mappings),
      PreP_cells = length(prep), reused_PreP_cells = 3200L, new_PreP_cells = 28800L,
      missing_eta_bank_seconds = bank_seconds, mapping_reference_seconds = mapping_seconds,
      total_seconds = proc.time()[["elapsed"]] - start,
      software_errors = 0L, patients_generated = 0L, stage2_executions = 0L,
      bootstrap_executions = 0L, formal_calibration_executions = 0L,
      formal_validation_executions = 0L, selected_design = NULL,
      qualification = "Planning and Binomial reference only; no hybrid admissibility or validation.")
    jsonlite::write_json(completion, file.path(out, "completion.json"),
                         pretty = TRUE, auto_unbox = TRUE, null = "null")
    print(range_summary, row.names = FALSE)
    cat("PASS: deterministic bounds comparison complete; new trials=0, bootstrap=0.\n")
    invisible(out)
  }, error = function(error) {
    saveRDS(list(config = cfg, ranges = ranges, error = conditionMessage(error),
                 checks_completed = checks, elapsed = proc.time()[["elapsed"]] - start),
            file.path(out, "failure_snapshot.rds"))
    stop(error)
  })
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) stop("Supply at most one new output directory.")
  run_target_bounds_comparison(if (length(args)) args[[1L]] else NULL)
}
