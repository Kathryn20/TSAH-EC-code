# Candidate construction entry. Pure contracts are shared with evidence validation.
# No trial generation is performed by sourcing this file.
source("R/calibration/calibration_contract.R", local = FALSE)

# Purpose: construct all threshold-pair mappings, deduplicate full M(x) vectors,
# retain every alias, and perform the fixed reference screen. Input: search list.
# Output: sealed preparation with raw pair traces, unique frozen planning maps,
# diagnostics and at most three shortlist IDs. No trial data are generated.
prepare_calibration_candidates <- function(search_config) {
  cfg <- .calibration_search_config(search_config)
  pairs <- expand.grid(eta = cfg$eta_grid, theta_U = cfg$theta_U_grid,
                        KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  pairs <- pairs[order(pairs$eta, pairs$theta_U), , drop = FALSE]
  rownames(pairs) <- NULL
  pairs$pair_id <- sprintf("pair-%03d", seq_len(nrow(pairs)))
  maps <- list(); ids <- character(nrow(pairs)); unique_candidates <- list()
  # Scoped copies reuse the existing builder, selector and probability formula.
  # Only repeated identical PreP calls are memoized across theta_U values. No
  # global function, numerical tolerance, selection rule or RNG state changes.
  cache <- new.env(parent = emptyenv())
  original_probability <- predictive_probability
  scope <- new.env(parent = environment(build_design_target_map))
  scope$predictive_probability <- function(n_S, x, m, control_prior, eta,
                                          experimental_prior = c(1, 1)) {
    args <- list(n_S = n_S, x = x, m = m, control_prior = control_prior,
                 eta = eta, experimental_prior = experimental_prior)
    key <- .target_rule_md5(args)
    if (!exists(key, envir = cache, inherits = FALSE)) {
      assign(key, do.call(original_probability, args), envir = cache)
    }
    get(key, envir = cache, inherits = FALSE)
  }
  scope$select_target_size <- select_target_size
  environment(scope$select_target_size) <- scope
  scope$build_target_map <- build_target_map
  environment(scope$build_target_map) <- scope
  builder <- build_design_target_map; environment(builder) <- scope
  fixed <- cfg[setdiff(names(cfg), c("eta_grid", "theta_U_grid"))]
  for (i in seq_len(nrow(pairs))) {
    args <- c(cfg[c("n_S", "r_L", "r_U", "experimental_prior", "control_prior",
                    "theta_L", "candidates")],
              list(eta = pairs$eta[i], theta_U = pairs$theta_U[i]))
    map <- do.call(builder, args)
    id <- paste0("candidate-", substr(.target_rule_md5(list(fixed = fixed,
      x = map$mapping$x, M = as.integer(map$mapping$M))), 1L, 16L))
    ids[i] <- id; maps[[pairs$pair_id[i]]] <- map
    if (is.null(unique_candidates[[id]])) {
      rule <- freeze_target_map(map, cfg$manuscript_commit, rule_id = id)
      unique_candidates[[id]] <- list(candidate_id = id, target_rule = rule,
        eta = pairs$eta[i], theta_U = pairs$theta_U[i], aliases = NULL,
        grid_scope = cfg$grid_scope, calibration_status = "not_calibrated")
    }
  }
  aliases <- pairs; aliases$candidate_id <- ids
  for (id in names(unique_candidates)) {
    unique_candidates[[id]]$aliases <- aliases[aliases$candidate_id == id, , drop = FALSE]
    rownames(unique_candidates[[id]]$aliases) <- NULL
  }
  screened <- screen_calibration_mappings(unique_candidates, cfg)
  payload <- c(list(schema = "tsah_calibration_candidates_v1", config = cfg,
    candidates = unique_candidates, pair_mappings = maps, aliases = aliases,
    threshold_pair_count = nrow(pairs), unique_mapping_count = length(unique_candidates),
    prep_cache_entries = length(ls(cache, all.names = TRUE)),
    test_only = TRUE, calibration_status = "not_calibrated", validation_status = "not_performed"),
    screened)
  c(payload, list(preparation_signature = .target_rule_md5(payload)))
}

# Purpose: share exact PoP/PreP calculations across continuation counts and eta.
# Input: fixed search config; output: the ordinary sealed candidate preparation.
# This is an algebraic cache; no rule, threshold, tolerance or RNG is changed.
.prepare_calibration_candidates_cached <- function(cfg,
    engine = environment(prepare_calibration_candidates)) {
  ns <- engine
  x <- seq.int(cfg$r_L + 1L, cfg$r_U - 1L)
  etas <- cfg$eta_grid
  prior_E <- cfg$experimental_prior
  prior_C <- cfg$control_prior
  prep <- array(NA_real_, dim = c(length(x), length(cfg$candidates), length(etas)))
  for (j in seq_along(cfg$candidates)) {
    m <- cfg$candidates[j]
    s <- 0:m
    p_C <- ns$beta_binomial_mass(m, prior_C[1L], prior_C[2L])
    pooled <- seq.int(min(x), max(x) + m)
    conditional <- vapply(pooled, function(k) {
      pop <- ns$posterior_superiority(prior_E[1L] + k, prior_E[2L] + cfg$n_S + m - k,
        prior_C[1L] + s, prior_C[2L] + m - s)
      vapply(etas, function(eta) sum(p_C[pop >= eta]), numeric(1))
    }, numeric(length(etas)))
    dim(conditional) <- c(length(etas), length(pooled))
    for (i in seq_along(x)) {
      p_E <- ns$beta_binomial_mass(m, prior_E[1L] + x[i], prior_E[2L] + cfg$n_S - x[i])
      columns <- x[i] + s - min(x) + 1L
      prep[i, j, ] <- vapply(seq_along(etas), function(h) {
        min(1, sum(p_E * conditional[h, columns]))
      }, numeric(1))
    }
  }
  scope <- new.env(parent = ns)
  scope$predictive_probability <- function(n_S, x, m, control_prior, eta, experimental_prior) {
    stopifnot(n_S == cfg$n_S, identical(control_prior, prior_C),
              identical(experimental_prior, prior_E))
    value <- prep[x - cfg$r_L, match(m, cfg$candidates), match(eta, etas)]
    stopifnot(is.finite(value))
    value
  }
  scope$build_design_target_map <- ns$build_design_target_map
  environment(scope$build_design_target_map) <- scope
  builder <- ns$prepare_calibration_candidates
  environment(builder) <- scope
  builder(cfg)
}

