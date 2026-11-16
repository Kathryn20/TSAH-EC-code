# Purpose: expose versioned manuscript design/search parameters.
# Input: current profile, or explicit historical compatibility profile.
# Output: a list with no chosen eta, theta_U, mapping, or calibrated M.
# Source: Overleaf 477eec3, Sections 7.1/7.3 and S2.
# This deliberately does not replace the historical prototype_config(), and
# does not implement the three config classes or a simulation scenario/DGP.
design_reference_parameters <- function(profile = c("current", "legacy_20261026",
                                                     "manuscript_1110", "manuscript_1111")) {
  profile <- match.arg(profile)
  if (profile != "legacy_20261026") return(list(
    manuscript_project = "6a31e0df97c5bf29b22afaf8",
    manuscript_commit = switch(profile,
      current = "477eec39a34b0099c05dc3c0a0e1c1dd83cebe76",
      manuscript_1111 = "a64f4ae8c67f56280ae5b2b19fe07ad02ec7d5bf",
      manuscript_1110 = "3d0b1ae7003dbf4a1f31d1f49696b991903c23bb"),
    status = "working_reference_not_calibrated",
    n_S = 70L, r_L = 20L, r_U = 50L, n_H = 300L,
    p0 = .45, p1 = .60,
    experimental_prior = c(1, 1), control_prior = c(4.5, 5.5),
    candidates = if (profile == "current") 155:200 else 101:200,
    eta_range = (90:99) / 100,
    theta_U_range = c(.50, .60, .70, .80), theta_L = .10,
    eta = NULL, theta_U = NULL, M = NULL,
    alpha_star = .05, kappa = .50, rho_min = .10, xi = .50,
    lambda = .50, cc_cap_rule = "M", x_for_aim1 = 42L,
    beta_X = c(.02, .12, -.15, -.02, .28, -.08),
    calibration_status = "not_performed", validation_status = "not_performed"
  ))
  # Explicit compatibility only. Existing artifacts retain their own bytes.
  list(
    manuscript_project = "6a31e0df97c5bf29b22afaf8",
    manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    status = "working_reference_not_calibrated",
    n_S = 68L, r_L = 28L, r_U = 45L, n_H = 230L,
    experimental_prior = c(1, 1), control_prior = c(9, 11),
    candidates = 140:200,
    eta_range = (90:99) / 100,
    theta_U_range = seq.int(35L, 60L, by = 5L) / 100, theta_L = .10,
    # Explicit NULLs also prevent R's $ partial matching from treating an
    # eta_range/theta_U_range as a chosen single threshold.
    eta = NULL, theta_U = NULL, M = NULL,
    alpha_star = .05, kappa = .50, rho_min = .10,
    cc_cap_rule = "M",
    illustration = list(x = 41L, eta = .93, theta_U = .35,
      interpretation = "Manuscript illustration only; not a selected mapping"),
    calibration_status = "not_performed",
    validation_status = "not_performed"
  )
}
