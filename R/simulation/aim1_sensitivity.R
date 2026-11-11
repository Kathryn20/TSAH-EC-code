# Prespecified one-factor fixed-input settings, manuscript Section 7.2 and S5.
# These settings reuse the validated primary target; they do not recalibrate it.
aim1_sensitivity_settings <- function() {
  list(
    kappa_030 = list(kappa = .30),
    kappa_070 = list(kappa = .70),
    no_truncation = list(weight_truncation = FALSE),
    omit_x5 = list(source_covariates = paste0("X", c(1:4, 6L))),
    historical_minus_020 = list(historical_logit_shift = -.20),
    historical_plus_020 = list(historical_logit_shift = .20),
    rho_min_025 = list(rho_min = .25),
    mild_baseline_shift = list(stage2_x5_mean = .10,
      baseline_profile = "mild_baseline_shift", methods = c("support", "planning_only"))
  )
}

.aim1_sensitivity_profile <- function(sensitivity) {
  primary <- list(kappa = .50, rho_min = .10, weight_truncation = TRUE,
    source_covariates = paste0("X", 1:6), historical_logit_shift = 0,
    stage2_x5_mean = 0, baseline_profile = "stable", methods = .aim1_methods)
  if (is.null(sensitivity)) return(primary)
  choices <- aim1_sensitivity_settings()
  if (!is.character(sensitivity) || length(sensitivity) != 1L ||
      is.na(sensitivity) || !sensitivity %in% names(choices)) {
    stop("Choose one prespecified Aim 1 sensitivity.", call. = FALSE)
  }
  primary$methods <- "support"
  utils::modifyList(primary, choices[[sensitivity]])
}

# Retain the Stage 1 calibrated coefficients. Translation of X5 in Stage 2
# changes the marginal-risk integral by an additive offset on the logit scale.
.aim1_apply_sensitivity_truth <- function(truth, sensitivity) {
  if (!identical(sensitivity, "mild_baseline_shift")) return(truth)
  offset <- truth$beta_X[[5L]] * .aim1_sensitivity_profile(sensitivity)$stage2_x5_mean
  truth$stage2_p_c <- prototype_trial_marginal_risk(truth$beta0 + offset, truth$beta_X)
  truth$stage2_p_e <- prototype_trial_marginal_risk(truth$beta0 + truth$betaT + offset, truth$beta_X)
  truth$stage2_ate <- truth$stage2_p_e - truth$stage2_p_c
  truth
}

.aim1_apply_sensitivity_config <- function(config, sensitivity) {
  if (is.null(sensitivity)) return(config)
  profile <- .aim1_sensitivity_profile(sensitivity)
  controls <- c("kappa", "rho_min", "weight_truncation", "source_covariates",
    "historical_logit_shift", "stage2_x5_mean")
  config[controls] <- profile[controls]
  config$aim1_sensitivity <- sensitivity
  config
}
