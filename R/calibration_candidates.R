# Candidate construction and exact Binomial REFERENCE screening only.
# Source: manuscript 3862145 Section 4.2 and Supplement S2. This module never
# generates a hybrid trial, selects an admissible hybrid design, or validates it.

.calibration_reference_cache <- new.env(parent = emptyenv())

# Purpose: bind an explicit search grid and reference-screen specification.
# Input: ordinary search list. Output: canonical list; no search expansion.
.calibration_search_config <- function(config) {
  required <- c("n_S", "r_L", "r_U", "experimental_prior", "control_prior",
    "theta_L", "eta_grid", "theta_U_grid", "candidates", "p0", "p1",
    "alpha_star", "manuscript_commit", "grid_scope")
  if (!is.list(config) || is.null(names(config)) || anyDuplicated(names(config)) ||
      !all(required %in% names(config))) {
    stop("Supply every explicit calibration-search field.", call. = FALSE)
  }
  probabilities <- function(value, name) {
    if (!is.numeric(value) || is.complex(value) || !length(value) ||
        any(!is.finite(value)) || any(value < 0 | value > 1)) {
      stop(name, " must contain finite probabilities.", call. = FALSE)
    }
    sort(unique(as.numeric(value)))
  }
  etas <- probabilities(config$eta_grid, "eta_grid")
  uppers <- probabilities(config$theta_U_grid, "theta_U_grid")
  planning <- .target_planning_config(c(config[c("n_S", "r_L", "r_U",
    "experimental_prior", "control_prior", "theta_L", "candidates")],
    list(eta = etas[1L], theta_U = uppers[1L])))
  if (planning$theta_L >= min(uppers)) stop("theta_L must be below every theta_U.", call. = FALSE)
  scalar <- function(value, name, open = FALSE) {
    if (!is.numeric(value) || is.complex(value) || length(value) != 1L ||
        !is.finite(value) || value < 0 || value > 1 ||
        (open && value %in% c(0, 1))) stop("Invalid search probability: ", name, call. = FALSE)
    as.numeric(value)
  }
  optional <- function(name, default) if (is.null(config[[name]])) default else config[[name]]
  max_shortlist <- optional("max_shortlist", 3L)
  if (!is.numeric(max_shortlist) || length(max_shortlist) != 1L ||
      !is.finite(max_shortlist) || max_shortlist != floor(max_shortlist) ||
      max_shortlist < 1L || max_shortlist > 3L) {
    stop("max_shortlist must be an integer from one to three.", call. = FALSE)
  }
  if (!is.character(config$grid_scope) || length(config$grid_scope) != 1L ||
      is.na(config$grid_scope) ||
      !config$grid_scope %in% c("debug_subgrid", "manuscript_grid")) {
    stop("Declare debug_subgrid or manuscript_grid scope explicitly.", call. = FALSE)
  }
  c(planning[c("n_S", "r_L", "r_U", "experimental_prior", "control_prior", "theta_L", "candidates")],
    list(eta_grid = etas, theta_U_grid = uppers,
      p0 = scalar(config$p0, "p0", TRUE), p1 = scalar(config$p1, "p1", TRUE),
      alpha_star = scalar(config$alpha_star, "alpha_star", TRUE),
      c0 = scalar(optional("c0", .05), "c0"), c1 = scalar(optional("c1", .80), "c1"),
      reference_c0 = scalar(optional("reference_c0", .10), "reference_c0"),
      reference_c1 = scalar(optional("reference_c1", .80), "reference_c1"),
      max_shortlist = as.integer(max_shortlist),
      manuscript_commit = .target_rule_commit(config$manuscript_commit),
      grid_scope = config$grid_scope))
}

# Purpose: apply the two deterministic, scenario-specific feasibility bounds.
# Input: one complete frozen mapping and reference probabilities/targets.
# Output: bounds and rejection reasons; passing never establishes admissibility.
check_calibration_feasibility <- function(rule, p0, p1, c0 = .05, c1 = .80) {
  validate_frozen_target_map(rule)
  for (name in c("p0", "p1", "c0", "c1")) check_probability(get(name), name, closed = TRUE)
  cfg <- rule$config
  early0 <- stats::pbinom(cfg$r_U - 1L, cfg$n_S, p0, lower.tail = FALSE)
  early1 <- stats::pbinom(cfg$r_U - 1L, cfg$n_S, p1, lower.tail = FALSE)
  maximum <- early1 + sum(stats::dbinom(rule$mapping$x, cfg$n_S, p1) * (rule$mapping$M > 0L))
  reasons <- c(if (early0 > c0) "stage1_null_early_positive_exceeds_c0",
               if (maximum < c1) "maximum_alternative_positive_below_c1")
  list(null_early_positive = early0, alternative_early_positive = early1,
    pi1_max = maximum, feasible = !length(reasons),
    reason = if (length(reasons)) paste(reasons, collapse = ";") else "feasibility_bounds_passed")
}

# Purpose: exact independent-Binomial Stage 2 reference rejection probability.
# Input: m, p_E, p_C and one-sided nominal alpha. Output: scalar q_tilde(m).
# This unpooled Wald reference uses no Stage 1 responses and no EC. Cache keys
# include every numerical input, including alpha_star; m=0 is explicitly zero.
exact_reference_probability <- function(m, p_e, p_c, alpha_star = .05) {
  check_count(m, "m")
  for (name in c("p_e", "p_c")) check_probability(get(name), name, closed = TRUE)
  check_probability(alpha_star, "alpha_star")
  if (m > .Machine$integer.max) stop("m is too large.", call. = FALSE)
  if (m == 0L) return(0)
  key <- .target_rule_md5(list(m = as.integer(m), p_e = as.numeric(p_e),
                             p_c = as.numeric(p_c), alpha_star = as.numeric(alpha_star)))
  if (exists(key, envir = .calibration_reference_cache, inherits = FALSE)) {
    return(get(key, envir = .calibration_reference_cache, inherits = FALSE))
  }
  proportion <- (0:m) / m
  numerator <- outer(proportion, proportion, "-")
  variance <- outer(proportion * (1 - proportion) / m,
                    proportion * (1 - proportion) / m, "+")
  z <- matrix(0, nrow = m + 1L, ncol = m + 1L)
  positive_variance <- variance > 0
  z[positive_variance] <- numerator[positive_variance] / sqrt(variance[positive_variance])
  z[!positive_variance & numerator > 0] <- Inf
  z[!positive_variance & numerator < 0] <- -Inf
  rejection <- z > stats::qnorm(1 - alpha_star)
  weights <- outer(stats::dbinom(0:m, m, p_e), stats::dbinom(0:m, m, p_c))
  probability <- sum(weights[rejection])
  if (!is.finite(probability) || probability < 0 || probability > 1 + 1e-12 ||
      abs(sum(weights) - 1) > 1e-10) stop("Exact reference enumeration failed.", call. = FALSE)
  probability <- min(1, probability)
  assign(key, probability, envir = .calibration_reference_cache)
  probability
}

# Purpose: rank only reference-screen survivors using the prespecified keys.
# Input: one row per unique mapping and an explicit cap. Output: ranked IDs.
# A zero-containing mapping mean is supplied from all continuation paths.
rank_reference_candidates <- function(table, max_shortlist = 3L) {
  fields <- c("candidate_id", "reference_pass", "reference_expected_enrollment",
              "pi_tilde_1", "max_M", "mean_M", "eta", "theta_U")
  if (!is.data.frame(table) || !all(fields %in% names(table)) ||
      !is.character(table$candidate_id) || anyNA(table$candidate_id) ||
      anyDuplicated(table$candidate_id) || any(!nzchar(table$candidate_id)) ||
      !is.logical(table$reference_pass) || anyNA(table$reference_pass)) {
    stop("Invalid reference ranking table.", call. = FALSE)
  }
  check_count(max_shortlist, "max_shortlist", 1L)
  if (max_shortlist > 3L) stop("At most three mappings may advance.", call. = FALSE)
  keep <- table[table$reference_pass, , drop = FALSE]
  for (name in fields[3:8]) {
    if (!is.numeric(keep[[name]]) || is.complex(keep[[name]]) || any(!is.finite(keep[[name]]))) {
      stop("Reference survivors need finite ranking metrics: ", name, call. = FALSE)
    }
  }
  if (!nrow(keep)) return(character())
  index <- order(keep$reference_expected_enrollment, -keep$pi_tilde_1,
    keep$max_M, keep$mean_M, keep$eta, keep$theta_U, method = "radix")
  head(keep$candidate_id[index], as.integer(max_shortlist))
}

# Purpose: evaluate feasibility/reference diagnostics for frozen candidate maps.
# Input: named candidate list and search config. Output: table, q cache export,
# shortlist IDs and an explicit reference-only status; no hybrid simulation.
screen_calibration_mappings <- function(candidates, search_config) {
  cfg <- .calibration_search_config(search_config)
  if (!is.list(candidates) || !length(candidates) || is.null(names(candidates)) ||
      anyDuplicated(names(candidates))) stop("Supply named unique candidates.", call. = FALSE)
  rows <- list(); q_rows <- list()
  for (id in names(candidates)) {
    candidate <- candidates[[id]]
    rule <- candidate$target_rule
    validate_frozen_target_map(rule, expected_manuscript_commit = cfg$manuscript_commit)
    expected <- .target_planning_config(c(cfg[c("n_S", "r_L", "r_U", "experimental_prior",
      "control_prior", "theta_L", "candidates")], list(eta = candidate$eta, theta_U = candidate$theta_U)))
    validate_frozen_target_map(rule, expected, cfg$manuscript_commit)
    expected_id <- paste0("candidate-", substr(.target_rule_md5(list(
      fixed = cfg[setdiff(names(cfg), c("eta_grid", "theta_U_grid"))],
      x = rule$mapping$x, M = as.integer(rule$mapping$M))), 1L, 16L))
    if (!identical(candidate$candidate_id, id) || !identical(rule$rule_id, id) ||
        !identical(id, expected_id)) {
      stop("Candidate identity disagrees with its frozen planning rule.", call. = FALSE)
    }
    feasibility <- check_calibration_feasibility(rule, cfg$p0, cfg$p1, cfg$c0, cfg$c1)
    p0 <- p1 <- enrollment <- NA_real_
    if (feasibility$feasible) {
      m <- sort(unique(rule$mapping$M))
      q <- data.frame(m = m,
        q_tilde_0 = vapply(m, exact_reference_probability, numeric(1), p_e = cfg$p0,
                          p_c = cfg$p0, alpha_star = cfg$alpha_star),
        q_tilde_1 = vapply(m, exact_reference_probability, numeric(1), p_e = cfg$p1,
                          p_c = cfg$p0, alpha_star = cfg$alpha_star))
      q_rows[[length(q_rows) + 1L]] <- q
      index <- match(rule$mapping$M, q$m)
      p0 <- feasibility$null_early_positive + sum(stats::dbinom(rule$mapping$x,
        cfg$n_S, cfg$p0) * q$q_tilde_0[index])
      p1 <- feasibility$alternative_early_positive + sum(stats::dbinom(rule$mapping$x,
        cfg$n_S, cfg$p1) * q$q_tilde_1[index])
      enrollment <- cfg$n_S + 2 * sum(stats::dbinom(rule$mapping$x,
        cfg$n_S, cfg$p1) * rule$mapping$M)
    }
    pass <- feasibility$feasible && p0 <= cfg$reference_c0 && p1 >= cfg$reference_c1
    reason <- if (!feasibility$feasible) feasibility$reason else if (!pass) {
      paste(c(if (p0 > cfg$reference_c0) "reference_null_above_threshold",
              if (p1 < cfg$reference_c1) "reference_alternative_below_threshold"), collapse = ";")
    } else "reference_screen_passed"
    rows[[id]] <- data.frame(candidate_id = id, rule_id = id, eta = candidate$eta,
      theta_U = candidate$theta_U, alias_count = nrow(candidate$aliases),
      max_M = max(rule$mapping$M), mean_M = mean(rule$mapping$M),
      null_early_positive = feasibility$null_early_positive,
      alternative_early_positive = feasibility$alternative_early_positive,
      pi1_max = feasibility$pi1_max, feasible = feasibility$feasible,
      pi_tilde_0 = p0, pi_tilde_1 = p1, reference_expected_enrollment = enrollment,
      reference_pass = pass, reason = reason, alpha_star = cfg$alpha_star,
      c0 = cfg$c0, c1 = cfg$c1, reference_c0 = cfg$reference_c0,
      reference_c1 = cfg$reference_c1, grid_scope = cfg$grid_scope,
      stringsAsFactors = FALSE)
  }
  table <- do.call(rbind, rows); rownames(table) <- NULL
  shortlisted <- rank_reference_candidates(table, cfg$max_shortlist)
  table$shortlist_rank <- match(table$candidate_id, shortlisted)
  table$advanced <- !is.na(table$shortlist_rank)
  q <- if (length(q_rows)) unique(do.call(rbind, q_rows)) else {
    data.frame(m = integer(), q_tilde_0 = numeric(), q_tilde_1 = numeric())
  }
  if (nrow(q)) q <- q[order(q$m), , drop = FALSE]
  rownames(q) <- NULL
  q$p0 <- rep(cfg$p0, nrow(q)); q$p1 <- rep(cfg$p1, nrow(q)); q$alpha_star <- rep(cfg$alpha_star, nrow(q))
  list(candidate_table = table, shortlist_ids = shortlisted, reference_q = q,
    status = if (length(shortlisted)) "reference_shortlist_prepared" else if (!any(table$feasible)) {
      "no_feasible_mapping_within_declared_grid"
    } else "no_candidate_advanced_under_prespecified_reference_screen",
    qualification = "Reference screening only; not hybrid admissibility or independent validation.")
}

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

# Purpose: reject stale/tampered preparation before a controller seals a search.
# Input: prepare_calibration_candidates() output. Output: invisible TRUE only.
# It validates stored traces/signatures, never regenerates predictive results.
validate_calibration_preparation <- function(preparation) {
  required <- c("schema", "config", "candidates", "pair_mappings", "aliases",
    "threshold_pair_count", "unique_mapping_count", "prep_cache_entries", "test_only",
    "calibration_status", "validation_status", "candidate_table", "shortlist_ids",
    "reference_q", "status", "qualification", "preparation_signature")
  if (!is.list(preparation) || !identical(names(preparation), required) ||
      !identical(preparation$schema, "tsah_calibration_candidates_v1") ||
      !identical(preparation$test_only, TRUE) ||
      !identical(preparation$calibration_status, "not_calibrated") ||
      !identical(preparation$validation_status, "not_performed") ||
      !identical(preparation$preparation_signature,
        .target_rule_md5(preparation[setdiff(names(preparation), "preparation_signature")]))) {
    stop("Invalid or changed calibration-candidate preparation.", call. = FALSE)
  }
  cfg <- .calibration_search_config(preparation$config)
  if (!identical(cfg, preparation$config) ||
      !identical(preparation$unique_mapping_count, length(preparation$candidates)) ||
      !identical(preparation$threshold_pair_count, nrow(preparation$aliases)) ||
      !identical(names(preparation$pair_mappings), preparation$aliases$pair_id)) {
    stop("Calibration preparation counts/configuration are inconsistent.", call. = FALSE)
  }
  for (pair_id in names(preparation$pair_mappings)) {
    .validate_target_map_payload(preparation$pair_mappings[[pair_id]])
  }
  for (id in names(preparation$candidates)) {
    candidate <- preparation$candidates[[id]]
    aliases <- preparation$aliases[preparation$aliases$candidate_id == id, , drop = FALSE]
    rownames(aliases) <- NULL
    if (!identical(candidate$aliases, aliases) || !nrow(aliases) ||
        candidate$eta != aliases$eta[1L] || candidate$theta_U != aliases$theta_U[1L]) {
      stop("Calibration representative/aliases changed.", call. = FALSE)
    }
    for (pair_id in aliases$pair_id) {
      if (!identical(as.integer(preparation$pair_mappings[[pair_id]]$mapping$M),
                     candidate$target_rule$mapping$M)) {
        stop("An alias does not share its candidate's full M(x) vector.", call. = FALSE)
      }
    }
  }
  screened <- screen_calibration_mappings(preparation$candidates, cfg)
  for (name in names(screened)) {
    if (!identical(preparation[[name]], screened[[name]])) {
      stop("Calibration reference screen changed: ", name, call. = FALSE)
    }
  }
  invisible(TRUE)
}
