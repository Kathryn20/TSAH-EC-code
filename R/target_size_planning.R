# Exploratory implementation of manuscript Section 4.1 and Supplement S1.
# Section 4.1 probabilities and Section 4.2 target selection.
# No EC information enters the planning reference model.

check_count <- function(value, name, lower = 0) {
  if (length(value) != 1L || !is.numeric(value) || !is.finite(value) ||
      value < lower || value != floor(value)) {
    stop(name, " must be a finite integer >= ", lower, call. = FALSE)
  }
}

check_probability <- function(value, name, closed = FALSE) {
  if (length(value) != 1L || !is.numeric(value) || !is.finite(value) ||
      value < 0 || value > 1 || (!closed && (value == 0 || value == 1))) {
    stop(name, if (closed) " must lie in [0,1]." else
           " must lie strictly between 0 and 1.", call. = FALSE)
  }
}

beta_binomial_mass <- function(m, a, b) {
  check_count(m, "m")
  if (!is.numeric(a) || length(a) != 1L || !is.numeric(b) || length(b) != 1L) {
    stop("a and b must each be a single positive finite beta shape parameter.")
  }
  check_prior(c(a, b), "beta shapes")
  s <- 0:m
  mass <- exp(lchoose(m, s) + lbeta(a + s, b + m - s) - lbeta(a, b))
  if (any(!is.finite(mass)) || abs(sum(mass) - 1) > 1e-9) {
    stop("Predictive mass calculation failed; not a zero-probability result.")
  }
  mass
}

# P(E > C) for independent beta variables. The finite beta-function sum
# uses integer a_E when available; otherwise use adaptive integration.
# a_C and b_C may be noninteger, including 0.45 and 0.55.
posterior_superiority <- function(a_E, b_E, a_C, b_C) {
  if (!is.numeric(b_E) || !is.numeric(a_C) || !is.numeric(b_C) ||
      any(!is.finite(c(b_E, a_C, b_C))) ||
      any(c(b_E, a_C, b_C) <= 0) || length(b_E) != 1L ||
      length(a_C) != length(b_C) || length(a_C) == 0L) {
    stop("Invalid beta posterior parameters.")
  }
  if (!is.numeric(a_E) || length(a_E) != 1L || !is.finite(a_E) || a_E <= 0) {
    stop("Invalid a_E.")
  }
  if (a_E != floor(a_E)) {
    probability <- vapply(seq_along(a_C), function(j) {
      integrated <- integrate(function(z) dbeta(z, a_E, b_E) * pbeta(z, a_C[j], b_C[j]),
                0, 1, rel.tol = 1e-10, abs.tol = 1e-12,
                subdivisions = 1000L)
      if (!identical(integrated$message, "OK") ||
          !is.finite(integrated$abs.error) || integrated$abs.error < 0) {
        stop("PoP numerical integration did not complete successfully.")
      }
      integrated$value
    }, numeric(1))
  } else {
    i <- 0:(a_E - 1)
    log_terms <- lbeta(outer(a_C, i, "+"), b_E + b_C) - lbeta(a_C, b_C)
    log_terms <- sweep(log_terms, 2, log(b_E + i) + lbeta(1 + i, b_E), "-")
    row_max <- apply(log_terms, 1, max)
    probability <- exp(row_max + log(rowSums(exp(log_terms - row_max))))
  }
  if (any(!is.finite(probability)) || any(probability < 0) ||
      any(probability > 1 + 1e-9)) stop("PoP calculation failed.")
  pmin(probability, 1)
}

check_prior <- function(prior, name) {
  if (!is.numeric(prior) || length(prior) != 2L ||
      any(!is.finite(prior)) || any(prior <= 0)) {
    stop(name, " must contain two positive finite beta shape parameters.")
  }
}

predictive_probability <- function(n_S, x, m, control_prior, eta,
                                   experimental_prior = c(1, 1)) {
  check_count(n_S, "n_S", 1)
  check_count(x, "x")
  check_count(m, "m", 1)
  if (x > n_S) stop("x must not exceed n_S.")
  if (!is.numeric(control_prior) || length(control_prior) != 2L ||
      any(!is.finite(control_prior)) || any(control_prior <= 0)) {
    stop("control_prior must contain two positive beta shape parameters.")
  }
  check_prior(experimental_prior, "experimental_prior")
  check_probability(eta, "eta", closed = TRUE)
  a_C <- control_prior[1]
  b_C <- control_prior[2]
  p_E <- beta_binomial_mass(m, experimental_prior[1] + x, experimental_prior[2] + n_S - x)
  p_C <- beta_binomial_mass(m, a_C, b_C)
  t <- 0:m
  conditional_success <- vapply(0:m, function(s) {
    pop <- posterior_superiority(experimental_prior[1] + x + s,
                                 experimental_prior[2] + n_S - x + m - s,
                                 a_C + t, b_C + m - t)
    sum(p_C[pop >= eta])
  }, numeric(1))
  prep <- sum(p_E * conditional_success)
  if (!is.finite(prep) || prep < 0 || prep > 1 + 1e-9) {
    stop("PreP calculation failed.")
  }
  min(prep, 1)
}

select_target_size <- function(n_S, x, control_prior, eta, theta_U,
                               candidates, theta_L = 0.10,
                               experimental_prior = c(1, 1), M_cap = NULL) {
  check_probability(theta_U, "theta_U", closed = TRUE)
  if (length(theta_L) != 1L || !is.numeric(theta_L) ||
      !is.finite(theta_L) || theta_L < 0 || theta_L >= theta_U) {
    stop("theta_L must satisfy 0 <= theta_L < theta_U.")
  }
  if (!is.numeric(candidates) || length(candidates) == 0L ||
      any(!is.finite(candidates)) || any(candidates < 1) ||
      any(candidates != floor(candidates))) stop("Invalid candidate grid.")
  candidates <- sort(unique(candidates))
  initial_candidates <- candidates
  if (is.null(M_cap)) M_cap <- max(candidates)
  check_count(M_cap, "M_cap", max(candidates))
  expanded <- FALSE
  prep <- vapply(candidates, function(m) {
    predictive_probability(n_S, x, m, control_prior, eta, experimental_prior)
  }, numeric(1))
  eligible <- candidates[prep >= theta_U]
  if (!length(eligible) && M_cap > max(candidates)) {
    additional <- seq.int(max(candidates) + 1L, M_cap)
    prep <- c(prep, vapply(additional, function(m) {
      predictive_probability(n_S, x, m, control_prior, eta, experimental_prior)
    }, numeric(1)))
    candidates <- c(candidates, additional)
    expanded <- TRUE
    eligible <- candidates[prep >= theta_U]
  }
  status <- if (length(eligible)) "selected" else if (max(prep) < theta_L) {
    "post_continuation_futility"
  } else "target_size_infeasible_within_grid"
  list(M = if (length(eligible)) min(eligible) else 0L,
       status = status, grid = data.frame(m = candidates, PreP = prep),
       config = list(n_S = n_S, x = x, experimental_prior = experimental_prior,
                     control_prior = control_prior, eta = eta,
                     theta_L = theta_L, theta_U = theta_U,
                     candidates = initial_candidates, searched_candidates = candidates,
                     M_cap = M_cap, expansion = expanded),
       calibration_status = "not_evaluated")
}
