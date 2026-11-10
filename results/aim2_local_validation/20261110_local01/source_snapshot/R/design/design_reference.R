# Purpose: expose the manuscript's current working design/search parameters.
# Input: none. This is a versioned reference snapshot, not a selected design.
# Output: a list with no chosen eta, theta_U, mapping, or calibrated M.
# Source: template.tex at df9e585, Section 7.1/7.3 (lines 965, 979, 1071-1081).
# This deliberately does not replace the historical prototype_config(), and
# does not implement the three config classes or a simulation scenario/DGP.
design_reference_parameters <- function() {
  list(
    manuscript_project = "6a31e0df97c5bf29b22afaf8",
    manuscript_commit = "df9e585fae98a6a0570388d68d17a64ac8117f4e",
    status = "working_reference_not_calibrated",
    n_S = 68L, r_L = 28L, r_U = 45L,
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
