# Manuscript Section 4.2. This file aggregates supplied full-Stage-2
# conditional decision probabilities; it does not estimate them by an old
# pooled-count Wald test or by the planning posterior success criterion.

check_stage1_bounds <- function(n_S, r_L, r_U) {
  check_count(n_S, "n_S", 1)
  check_count(r_L, "r_L")
  check_count(r_U, "r_U", 1)
  if (r_L >= r_U || r_U > n_S) stop("Require 0 <= r_L < r_U <= n_S.")
}

build_target_map <- function(n_S, r_L, r_U, experimental_prior,
                             control_prior, eta, theta_L, theta_U,
                             candidates, M_cap = NULL) {
  check_stage1_bounds(n_S, r_L, r_U)
  check_prior(experimental_prior, "experimental_prior")
  check_prior(control_prior, "control_prior")
  continuation <- which((0:n_S) > r_L & (0:n_S) < r_U) - 1L
  if (!length(continuation)) stop("No continuation counts for target mapping.")
  paths <- lapply(continuation, function(x) {
    select_target_size(n_S, x, control_prior, eta, theta_U, candidates,
                       theta_L, experimental_prior, M_cap)
  })
  mapping <- data.frame(
    x = continuation,
    M = vapply(paths, function(z) z$M, numeric(1)),
    status = vapply(paths, function(z) z$status, character(1)),
    max_PreP = vapply(paths, function(z) max(z$grid$PreP), numeric(1))
  )
  structure(list(mapping = mapping, path_results = paths,
                 config = list(n_S = n_S, r_L = r_L, r_U = r_U,
                   experimental_prior = experimental_prior,
                   control_prior = control_prior, eta = eta,
                   theta_L = theta_L, theta_U = theta_U,
                   candidates = candidates, M_cap = M_cap),
                 calibration_status = "not_evaluated"),
            class = "tsah_target_map")
}

evaluate_target_map <- function(target_map, p0, p1, alpha_star,
                                q = NULL, q_source = NULL,
                                c0 = 0.05, c1 = 0.80) {
  if (!inherits(target_map, "tsah_target_map")) stop("Supply build_target_map() output.")
  for (name in c("p0", "p1", "alpha_star", "c0", "c1")) {
    check_probability(get(name), name)
  }
  cfg <- target_map$config
  map <- target_map$mapping
  n <- cfg$n_S
  # Exact Stage 1 contributions under the two reference scenarios.
  alpha1 <- pbinom(cfg$r_U - 1, n, p0, lower.tail = FALSE)
  beta1 <- pbinom(cfg$r_L, n, p1)
  early_positive1 <- pbinom(cfg$r_U - 1, n, p1, lower.tail = FALSE)
  base <- list(alpha1 = alpha1, beta1 = beta1,
               alternative_early_positive = early_positive1,
               alpha_star = alpha_star, c0 = c0, c1 = c1,
               reference_rates = c(p0 = p0, p1 = p1))
  if (is.null(q)) {
    return(c(base, list(status = "pending_stage2_probabilities",
                        admissible = NA, mapping = map)))
  }
  # One row for every M>0 path, optionally also M=0 paths. Probabilities
  # must be conditional on x and evaluated under this complete rule,
  # including this alpha_star. Provenance is caller-supplied, not certified.
  if (!is.character(q_source) || length(q_source) != 1L ||
      is.na(q_source) || !nzchar(q_source)) stop("Provide q_source provenance.")
  required <- c("x", "M", "q0", "q1")
  if (!is.data.frame(q) || !all(required %in% names(q)) ||
      anyDuplicated(q$x) || any(!q$x %in% map$x)) stop("Invalid q table.")
  if (!all(vapply(q[required], is.numeric, logical(1))) ||
      any(!is.finite(as.matrix(q[required]))) ||
      any(q$q0 < 0 | q$q0 > 1 | q$q1 < 0 | q$q1 > 1)) {
    stop("q requires finite numerical probabilities in [0,1].")
  }
  index <- match(map$x, q$x)
  active <- map$M > 0
  if (anyNA(index[active])) stop("Missing full-Stage-2 probabilities for an active path.")
  supplied <- !is.na(index)
  if (any(map$M[supplied] != q$M[index[supplied]])) stop("q M values do not match target map.")
  zero_supplied <- supplied & !active
  if (any(q$q0[index[zero_supplied]] != 0 | q$q1[index[zero_supplied]] != 0)) {
    stop("M=0 paths must have q0=q1=0.")
  }
  map$q0 <- map$q1 <- 0
  map$q0[active] <- q$q0[index[active]]
  map$q1[active] <- q$q1[index[active]]
  map$null_path_mass <- dbinom(map$x, n, p0)
  map$alternative_path_mass <- dbinom(map$x, n, p1)
  alpha2 <- sum(map$null_path_mass * map$q0)
  beta2 <- sum(map$alternative_path_mass * (1 - map$q1))
  pos0 <- alpha1 + alpha2
  pos1 <- early_positive1 + sum(map$alternative_path_mass * map$q1)
  stopifnot(abs(pos1 - (1 - beta1 - beta2)) < 1e-10)
  c(base, list(status = "evaluated_from_supplied_q", q_source = q_source,
              alpha2 = alpha2, beta2 = beta2,
              P_pos0 = pos0, P_pos1 = pos1,
              meets_c0 = pos0 <= c0, meets_c1 = pos1 >= c1,
              admissible = pos0 <= c0 && pos1 >= c1, mapping = map,
              qualification = paste("Point-probability assessment only; supplied q must",
                "match the complete rule and alpha_star. Estimated q requires",
                "separate Monte Carlo uncertainty and unresolved-decision assessment.")))
}
