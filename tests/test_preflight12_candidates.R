# Small deterministic tests only: no full grid, RNG allocation or trial calls.
source("R/load_design.R", local = FALSE)
source("R/calibration/calibration_candidates.R", local = FALSE)
source("development/preflight/calibration_preflight12_candidates.R", local = FALSE)

run_preflight12_candidate_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Preflight12-candidate check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  config <- list(n_S = 5L, r_L = 1L, r_U = 4L,
    experimental_prior = c(1, 1), control_prior = c(9, 11), theta_L = .10,
    eta_grid = c(.80, .90), theta_U_grid = c(.35, .50), candidates = 8:9,
    p0 = .01, p1 = .99, alpha_star = .05,
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    grid_scope = "debug_subgrid")
  legacy <- list(prepare_calibration_candidates, build_design_target_map,
    build_target_map, select_target_size, predictive_probability,
    posterior_superiority, beta_binomial_mass)
  rng_exists <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  rng_before <- if (rng_exists) get(".Random.seed", envir = .GlobalEnv) else NULL
  kind_before <- RNGkind()
  expected <- prepare_calibration_candidates(config)
  events <- list()
  actual <- prepare_preflight12_candidates(config, function(event) {
    events[[length(events) + 1L]] <<- event
  })
  check(identical(actual$preparation, expected),
    "all preparation values, complete traces, mapping IDs, aliases and signature are identical")
  check(isTRUE(validate_calibration_preparation(actual$preparation)),
    "unchanged legacy preparation validates")
  check(identical(legacy, list(prepare_calibration_candidates, build_design_target_map,
    build_target_map, select_target_size, predictive_probability,
    posterior_superiority, beta_binomial_mass)), "global functions remain identical")
  check(all(actual$memoization_audit$cloned_bodies_identical), "local clone function bodies unchanged")
  check(identical(rng_exists, exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) &&
    identical(rng_before, if (rng_exists) get(".Random.seed", envir = .GlobalEnv) else NULL) &&
    identical(kind_before, RNGkind()), "no RNG state created or consumed")
  check(actual$memoization_audit$counts$pop_hits > 0L &&
    actual$memoization_audit$counts$mass_hits > 0L, "both exact caches actually reused")
  check(actual$memoization_audit$posterior_entries == actual$memoization_audit$counts$pop_computed &&
    actual$memoization_audit$mass_entries == actual$memoization_audit$counts$mass_computed,
    "cache counts expose actual legacy computations")
  check(identical(events[[1L]]$event, "preparation_started") &&
    identical(tail(events, 1L)[[1L]]$event, "preparation_completed"), "progress events emitted")
  check(all(vapply(actual$preparation$pair_mappings, function(map) {
    identical(map$mapping$x, 2:3) && all(map$mapping$M %in% c(0L, 8:9)) &&
      all(vapply(map$path_results, function(path) identical(path$grid$m, 8:9) &&
        !path$config$expansion, logical(1)))
  }, logical(1))), "all continuation paths, M0 and fixed search traces retained")

  memo <- .preflight12_probability_cache(.calibration_search_config(config))
  pop_args <- list(a_E = 3, b_E = 7, a_C = 9 + 0:8, b_C = 11 + 8 - 0:8)
  check(identical(do.call(memo$posterior_superiority, pop_args),
    do.call(posterior_superiority, pop_args)), "fixed-grid vector shortcut is exact")
  check(identical(do.call(memo$posterior_superiority, pop_args),
    do.call(posterior_superiority, pop_args)), "repeated posterior lookup exact")
  variations <- list(list(a_E = 4), list(b_E = 8),
    list(a_C = pop_args$a_C + .25), list(b_C = pop_args$b_C + .25),
    list(a_C = pop_args$a_C[-1L], b_C = pop_args$b_C[-1L]))
  for (variation in variations) {
    args <- pop_args; args[names(variation)] <- variation
    check(identical(do.call(memo$posterior_superiority, args),
      do.call(posterior_superiority, args)), "every posterior argument is cache-bound")
  }
  check(max(abs(memo$posterior_superiority(1, 1, 1:4, 4:1) - (4:1)/5)) < 1e-14,
    "independent uniform-experimental posterior identity")
  check(identical(memo$posterior_superiority(2.5, 4, 3, 5),
    posterior_superiority(2.5, 4, 3, 5)), "legacy noninteger integration branch unchanged")
  check(max(abs(memo$beta_binomial_mass(2L, 1, 1) - rep(1/3, 3))) < 1e-14,
    "independent uniform beta-binomial identity")
  for (args in list(list(m = 2L, a = 1, b = 1), list(m = 3L, a = 1, b = 1),
      list(m = 2L, a = 2, b = 1), list(m = 2L, a = 1, b = 2))) {
    check(identical(do.call(memo$beta_binomial_mass, args), do.call(beta_binomial_mass, args)),
      "all beta-binomial arguments are cache-bound")
  }
  check(!identical(.preflight12_numeric_key(list(a = 1)),
    .preflight12_numeric_key(list(a = 1 + .Machine$double.eps))), "adjacent doubles have distinct exact keys")
  check(!identical(.preflight12_numeric_key(list(a = 1L)),
    .preflight12_numeric_key(list(a = 1))), "numeric types are recorded")
  check(!identical(.preflight12_numeric_key(list(a = c(1, 2), b = 3)),
    .preflight12_numeric_key(list(a = 1, b = c(2, 3)))), "argument/vector boundaries recorded")
  check(is.null(.preflight12_numeric_key(list(a = NA_real_))) &&
    is.null(.preflight12_numeric_key(list(a = setNames(1, "shape")))),
    "unsupported or nonfinite inputs bypass caching")
  for (args in list(list(0, 1, 1, 1), list(1, 0, 1, 1),
      list(1, 1, NA_real_, 1), list(1, 1, c(1, 2), 1), list("1", 1, 1, 1))) {
    check(rejects(do.call(memo$posterior_superiority, args)), "invalid posterior inputs still stop")
  }
  for (args in list(list(0.5, 1, 1), list(2L, 0, 1), list(2L, 1, NA_real_))) {
    check(rejects(do.call(memo$beta_binomial_mass, args)), "invalid beta-binomial inputs still stop")
  }
  check(rejects(prepare_preflight12_candidates(config, progress = TRUE)), "invalid progress interface stops")
  bad <- config; bad$candidates <- 0L
  check(rejects(prepare_preflight12_candidates(bad)), "invalid config rejected before preparation")
  check(actual$memoization_audit$trial_executions == 0L &&
    actual$memoization_audit$bootstrap_executions == 0L &&
    actual$memoization_audit$patients_generated == 0L, "preflight carries zero stochastic execution counters")
  cat("Preflight12-candidate checks passed:", checks, "\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_preflight12_candidate_tests()
