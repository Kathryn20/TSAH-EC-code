# Fixed-input debug DGP from manuscript Section 7.
# Stage 1 response count x is supplied separately: these unconditional baselines
# do not estimate a conditional q_j(x,m), and no Stage 1 outcomes are fabricated.

# Purpose: deterministically integrate a trial-population response probability.
# Inputs: outcome intercept and six prognostic coefficients.
# Output: marginal Bernoulli response risk; no Monte Carlo draws are used.
prototype_trial_marginal_risk <- function(intercept, beta_X) {
  if (!is.numeric(intercept) || length(intercept) != 1L ||
      !is.finite(intercept) || !is.numeric(beta_X) || length(beta_X) != 6L ||
      any(!is.finite(beta_X))) stop("Invalid outcome-model coefficients.", call. = FALSE)
  binary <- as.matrix(expand.grid(X1 = 0:1, X2 = 0:1, X3 = 0:1))
  probabilities <- apply(binary, 1L, function(z) {
    prod(ifelse(z == 1, c(.15, .50, .50), 1 - c(.15, .50, .50)))
  })
  shift <- drop(binary %*% beta_X[1:3]) + sum(beta_X[4:6] * c(-5, 0, 0))
  normal_sd <- sqrt(sum((beta_X[4:6] * c(.10, .25, .25))^2))
  risks <- vapply(shift, function(z) {
    if (normal_sd == 0) return(stats::plogis(intercept + z))
    ans <- stats::integrate(function(v) {
      stats::plogis(intercept + z + normal_sd * v) * stats::dnorm(v)
    }, -Inf, Inf, rel.tol = 1e-11, abs.tol = 1e-12,
    subdivisions = 200L, stop.on.error = TRUE)
    if (!is.finite(ans$value) || ans$value < 0 || ans$value > 1 ||
        !identical(ans$message, "OK")) {
      stop("Outcome-model truth integration failed; correct the DGP before running.", call. = FALSE)
    }
    ans$value
  }, numeric(1))
  sum(probabilities * risks)
}

# Purpose: choose the generating coefficients from target marginal trial risks.
# Inputs: prototype config (H0 or H1, beta_X; optional explicit p0/p1 fields).
# Output: coefficients, target risks, achieved risks and true marginal ATE.
calibrate_prototype_truth <- function(config) {
  beta_X <- config$beta_X
  p0 <- if (is.null(config$p0)) .45 else config$p0
  p1 <- if (identical(config$scenario, "H0")) p0 else {
    if (is.null(config$p1)) .60 else config$p1
  }
  if (any(!is.finite(c(p0, p1))) || any(c(p0, p1) <= 0 | c(p0, p1) >= 1)) {
    stop("DGP target risks must lie strictly between zero and one.", call. = FALSE)
  }
  root_for <- function(p) {
    center <- stats::qlogis(p) - sum(beta_X * c(.15, .50, .50, -5, 0, 0))
    stats::uniroot(function(intercept) {
      prototype_trial_marginal_risk(intercept, beta_X) - p
    }, c(center - 20, center + 20), tol = 1e-11, maxiter = 1000L,
    check.conv = TRUE)$root
  }
  beta0 <- root_for(p0)
  betaT <- if (p1 == p0) 0 else root_for(p1) - beta0
  achieved <- c(control = prototype_trial_marginal_risk(beta0, beta_X),
                experimental = prototype_trial_marginal_risk(beta0 + betaT, beta_X))
  if (any(!is.finite(c(beta0, betaT, achieved))) ||
      max(abs(achieved - c(p0, p1))) > 1e-9) {
    stop("DGP marginal-risk calibration failed; no trial was generated.", call. = FALSE)
  }
  list(beta0 = beta0, betaT = betaT, beta_X = beta_X, p0 = p0, p1 = p1,
       tau = p1 - p0, achieved = achieved,
       calibration = "enumerate_8_binary_combinations_and_normal_integration")
}

.prototype_draw_baselines <- function(n, prefix, shifted = rep(FALSE, n)) {
  if (length(shifted) != n || anyNA(shifted) || !is.logical(shifted)) {
    stop("Invalid historical component assignments.", call. = FALSE)
  }
  data.frame(
    id = sprintf("%s_%04d", prefix, seq_len(n)),
    X1 = stats::rbinom(n, 1L, .15),
    X2 = stats::rbinom(n, 1L, ifelse(shifted, .20, .50)),
    X3 = stats::rbinom(n, 1L, ifelse(shifted, .80, .50)),
    X4 = stats::rnorm(n, -5, .10),
    X5 = stats::rnorm(n, ifelse(shifted, 1, 0), ifelse(shifted, .50, .25)),
    X6 = stats::rnorm(n, ifelse(shifted, 2, 0), ifelse(shifted, .50, .25)),
    stringsAsFactors = FALSE
  )
}

# Purpose: generate the fixed-input replicate's covariates only.
# Inputs: validated config and independent named random-number streams.
# Output: Stage 1/history/candidate-trial baseline frames and deterministic truth.
generate_prototype_data <- function(config, streams, audit = NULL) {
  truth <- calibrate_prototype_truth(config)
  stage1 <- with_prototype_rng(streams$stage1_baselines,
    .prototype_draw_baselines(config$n_S, "S1"))
  historical <- with_prototype_rng(streams$historical_baselines, {
    shifted <- stats::rbinom(config$n_H, 1L, 1 - config$lambda) == 1L
    out <- .prototype_draw_baselines(config$n_H, "H", shifted)
    out$hist_component <- ifelse(shifted, "shifted", "trial_aligned")
    out
  })
  trial_candidates <- with_prototype_rng(streams$trial_baselines,
    .prototype_draw_baselines(2L * config$M, "T"))
  for (z in list(stage1, historical, trial_candidates)) {
    validate_prototype_baselines(z, config)
  }
  audit_event(audit, "data", "baselines_generated", list(
    n_stage1 = nrow(stage1), supplied_x = config$x,
    stage1_outcomes_generated = FALSE, n_historical = nrow(historical),
    historical_components = as.list(table(historical$hist_component)),
    n_trial_candidates = nrow(trial_candidates), truth = truth))
  list(stage1 = stage1, historical = historical,
       trial_candidates = trial_candidates, truth = truth)
}

# Purpose: generate endpoint outcomes only after recruitment/EC lock decisions.
# Inputs: completed baseline-only implementation and historical frame, DGP truth,
# config and dedicated trial/history outcome streams.
# Output: outcome-complete trial and historical data; Stage 1 remains excluded.
draw_prototype_outcomes <- function(implementation, historical, truth, config,
                                    streams, audit = NULL) {
  if (!is.list(implementation) || !is.data.frame(implementation$trial)) {
    stop("A completed Stage 2 implementation is required before outcomes.", call. = FALSE)
  }
  trial <- implementation$trial
  validate_prototype_baselines(trial, config)
  validate_prototype_baselines(historical, config)
  if (!"arm" %in% names(trial) || anyNA(trial$arm) ||
      any(!trial$arm %in% c("E", "CC"))) {
    stop("Trial outcomes require valid completed E/CC assignments.", call. = FALSE)
  }
  if ("Y" %in% names(trial) || "Y" %in% names(historical)) {
    stop("Outcomes must not already exist before their dedicated generation step.", call. = FALSE)
  }
  linear <- function(z) drop(as.matrix(z[config$covariates]) %*% truth$beta_X)
  p_trial <- stats::plogis(truth$beta0 + truth$betaT * (trial$arm == "E") + linear(trial))
  p_hist <- stats::plogis(truth$beta0 + linear(historical))
  if (any(!is.finite(c(p_trial, p_hist)))) {
    stop("Nonfinite generating outcome probabilities.", call. = FALSE)
  }
  trial$Y <- with_prototype_rng(streams$trial_outcomes,
    stats::rbinom(nrow(trial), 1L, p_trial))
  historical$Y <- with_prototype_rng(streams$historical_outcomes,
    stats::rbinom(nrow(historical), 1L, p_hist))
  audit_event(audit, "outcomes", "generated_after_recruitment_and_lock", list(
    n_e = sum(trial$arm == "E"), n_cc = sum(trial$arm == "CC"),
    n_historical = nrow(historical), stage1_in_final_analysis = FALSE))
  list(trial = trial, historical = historical)
}
