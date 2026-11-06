# Finite small-grid/reference fixtures; no hybrid trial or formal grid search.
source("R/load_design.R")
source("R/calibration/calibration_candidates.R")

run_calibration_candidate_tests <- function() {
  checks <- 0L
  check <- function(x, label) {
    checks <<- checks + 1L
    if (!isTRUE(x)) stop("Calibration-candidate check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
  config <- list(n_S = 5L, r_L = 1L, r_U = 4L,
    experimental_prior = c(1, 1), control_prior = c(9, 11), theta_L = .10,
    eta_grid = c(.80, .80), theta_U_grid = c(.35 + 1e-12, .35), candidates = 8L,
    p0 = .01, p1 = .99, alpha_star = .05,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    grid_scope = "debug_subgrid")
  original_functions <- list(build_design_target_map, build_target_map,
                             select_target_size, predictive_probability)
  set.seed(1973); old_seed <- .Random.seed; old_kind <- RNGkind()
  prepared <- prepare_calibration_candidates(config)
  check(identical(original_functions, list(build_design_target_map,
    build_target_map, select_target_size, predictive_probability)), "scoped caching does not replace global helpers")
  check(identical(old_seed, .Random.seed) && identical(old_kind, RNGkind()), "preparation consumes no trial RNG")
  check(prepared$threshold_pair_count == 2L && prepared$unique_mapping_count == 1L,
        "complete-vector dedup retains both threshold aliases")
  id <- names(prepared$candidates)[1L]
  candidate <- prepared$candidates[[id]]
  check(nrow(candidate$aliases) == 2L && candidate$theta_U == .35,
        "ascending threshold pair supplies representative")
  check(identical(candidate$target_rule$mapping$x, 2:3) &&
        identical(candidate$target_rule$mapping$M, c(0L, 8L)),
        "all continuation paths and M0 preserved")
  check(prepared$prep_cache_entries == 2L,
        "identical PreP inputs reused across theta_U values")
  check(all(vapply(prepared$pair_mappings, function(map) {
    all(map$config$candidates == 8L) && all(vapply(map$path_results,
      function(path) !path$config$expansion && length(path$grid$m) == 1L && path$grid$m == 8, logical(1)))
  }, logical(1))), "subgrid never expanded")
  check(identical(candidate$target_rule$calibration_status, "not_calibrated") &&
        is.na(candidate$target_rule$admissible) && prepared$test_only,
        "reference screening never certifies hybrid admissibility")
  check(identical(prepared$shortlist_ids, id) && prepared$candidate_table$advanced,
        "eligible reference mapping advances")
  check(prepared$candidate_table$mean_M == 4 && prepared$candidate_table$max_M == 8,
        "mean M includes zero continuation paths")
  expected_enrollment <- 5 + 2 * stats::dbinom(3, 5, .99) * 8
  check(abs(prepared$candidate_table$reference_expected_enrollment - expected_enrollment) < 1e-13,
        "reference enrollment is nS plus 2M weighted by H1 continuation mass")
  check(isTRUE(validate_frozen_target_map(candidate$target_rule)), "frozen full mapping structurally valid")
  check(identical(prepared$preparation_signature,
    .target_rule_md5(prepared[setdiff(names(prepared), "preparation_signature")])), "preparation signature covers all aliases and traces")

  check(exact_reference_probability(0, .6, .45, .05) == 0, "m0 reference rejection is zero")
  check(abs(exact_reference_probability(1, .6, .45, .05) - .6 * .55) < 1e-15,
        "m1 hand enumeration rejects only E1/C0 with zero denominator")
  check(abs(exact_reference_probability(1, .6, .45, .50) - .6 * .55) < 1e-15,
        "strict greater-than rejection excludes Z exactly zero at a zero critical value")
  check(exact_reference_probability(1, 1, 0, .05) == 1 &&
        exact_reference_probability(1, 0, 1, .05) == 0 &&
        exact_reference_probability(1, 1, 1, .05) == 0 &&
        exact_reference_probability(1, 0, 0, .05) == 0,
        "zero-denominator positive negative and zero numerators")
  slow <- function(m, p_e, p_c, alpha) {
    answer <- 0
    for (s in 0:m) for (t in 0:m) {
      numerator <- s/m - t/m
      se <- sqrt((s/m) * (1-s/m)/m + (t/m) * (1-t/m)/m)
      z <- if (se > 0) numerator/se else if (numerator > 0) Inf else if (numerator < 0) -Inf else 0
      if (z > qnorm(1-alpha)) answer <- answer + dbinom(s,m,p_e) * dbinom(t,m,p_c)
    }
    answer
  }
  for (m in 2:5) check(abs(exact_reference_probability(m,.6,.45,.05) -
    slow(m,.6,.45,.05)) < 1e-14, "independent nested-loop enumeration agrees")
  q1 <- exact_reference_probability(10,.6,.45,.05)
  q2 <- exact_reference_probability(10,.6,.45,.25)
  check(q2 > q1 && identical(q1, exact_reference_probability(10,.6,.45,.05)),
        "alpha_star changes cache key and repeat lookup is exact")
  check(exact_reference_probability(10,.6,.2,.05) > q1,
        "control probability changes cache key")
  for (args in list(list(-1,.6,.45,.05), list(1.5,.6,.45,.05),
                   list(1,.6,.45,0), list(1,.6,NA_real_,.05))) {
    check(rejects(do.call(exact_reference_probability,args)), "invalid reference inputs stop")
  }

  feasibility <- check_calibration_feasibility(candidate$target_rule,.99,.99,.05,.80)
  check(!feasibility$feasible && grepl("stage1_null", feasibility$reason), "null Stage1 gate can rule out every mapping")
  feasibility <- check_calibration_feasibility(candidate$target_rule,.01,.2,.05,.80)
  expected_max <- pbinom(3,5,.2,lower.tail=FALSE) + dbinom(3,5,.2)
  check(!feasibility$feasible && abs(feasibility$pi1_max-expected_max) < 1e-14,
        "maximum alternative bound counts only active paths and early positives")
  bad_config <- config; bad_config$p0 <- .99
  rejected <- prepare_calibration_candidates(bad_config)
  check(!length(rejected$shortlist_ids) && nrow(rejected$reference_q) == 0 &&
        all(is.na(rejected$candidate_table$pi_tilde_0)), "feasibility failures are not reference-enumerated")
  bad_config <- config; bad_config$reference_c1 <- 1
  rejected <- prepare_calibration_candidates(bad_config)
  check(!length(rejected$shortlist_ids) &&
        rejected$status == "no_candidate_advanced_under_prespecified_reference_screen",
        "reference-empty status does not assert hybrid infeasibility")

  ranking <- data.frame(candidate_id = letters[1:7], reference_pass = TRUE,
    reference_expected_enrollment = c(101,100,100,100,100,100,100),
    pi_tilde_1 = c(.9,.81,.9,.9,.9,.9,.9),
    max_M = c(140,140,150,140,140,140,140),
    mean_M = c(100,100,100,110,100,100,100),
    eta = c(.93,.93,.93,.93,.94,.93,.93),
    theta_U = c(.35,.35,.35,.35,.35,.45,.35))
  check(identical(rank_reference_candidates(ranking), c("g","f","e")), "all prespecified ranking priorities and max3")
  ranking$reference_pass[ranking$candidate_id == "g"] <- FALSE
  check(identical(rank_reference_candidates(ranking,1L), "f"), "failed reference candidates do not advance")
  ranking$reference_pass <- FALSE
  check(!length(rank_reference_candidates(ranking)), "no survivors gives empty shortlist")
  check(rejects(rank_reference_candidates(ranking,4)), "shortlist cap cannot exceed three")
  ranking$reference_pass[1L] <- TRUE; ranking$pi_tilde_1[1L] <- NA_real_
  check(rejects(rank_reference_candidates(ranking)), "survivor missing ranking metric stops")
  for (change in list(list(grid_scope="unclear"),list(alpha_star=0),
                     list(theta_U_grid=.05),list(max_shortlist=4),list(candidates=0))) {
    bad <- config; bad[names(change)] <- change
    check(rejects(.calibration_search_config(bad)), "invalid search setting stops")
  }
  changed <- config; changed$alpha_star <- .10
  changed_prepared <- prepare_calibration_candidates(changed)
  check(!identical(names(changed_prepared$candidates), names(prepared$candidates)),
        "candidate identity binds nominal analysis level")
  check(isTRUE(all.equal(prepared$reference_q$q_tilde_0,
    vapply(prepared$reference_q$m, exact_reference_probability, numeric(1),
      p_e=.01,p_c=.01,alpha_star=.05))), "reference export contains the declared q inputs")
  check(isTRUE(validate_calibration_preparation(prepared)), "controller can validate the complete preparation")
  altered <- prepared; altered$config$alpha_star <- .20
  check(rejects(validate_calibration_preparation(altered)), "changed search configuration invalidates preparation")
  check(rejects(screen_calibration_mappings(prepared$candidates, changed)),
        "old candidate IDs cannot be evaluated under changed nominal alpha")
  cat("Calibration-candidate checks passed:", checks, "\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_calibration_candidate_tests()
