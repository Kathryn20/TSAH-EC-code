# Verify the clean design-only entry point and versioned working reference.
# This process sources no DGP and never calls a complete-trial simulator.
source("R/load_design.R")
checks <- 0L
check <- function(...) {
  stopifnot(...)
  checks <<- checks + 1L
}
check(!exists("generate_prototype_data", inherits = FALSE),
      !exists("draw_prototype_outcomes", inherits = FALSE),
      !exists("run_fixed_input_replicate", inherits = FALSE))
reference <- design_reference_parameters()
check(identical(reference$status, "working_reference_not_calibrated"),
      identical(reference$calibration_status, "not_performed"),
      identical(reference$validation_status, "not_performed"),
      is.null(reference$M), is.null(reference$eta), is.null(reference$theta_U))
# Current paper boundary cases; the sizing-test cutoff 39 is not an interim gate.
gate <- function(x) stage1_gate(x, reference$n_S, reference$r_L, reference$r_U)
check(gate(20)$decision == "futility", gate(21)$is_continuation,
      gate(49)$is_continuation, gate(50)$decision == "early_positive")
check(identical(reference$control_prior, c(4.5, 5.5)),
      identical(range(reference$candidates), c(101L, 200L)), reference$n_H == 300L,
      length(reference$eta_range) * length(reference$theta_U_range) == 40L)
legacy <- design_reference_parameters("legacy_20261026")
check(legacy$n_S == 68L, legacy$n_H == 230L,
      identical(legacy$control_prior, c(9, 11)))
check(identical(prototype_config()$n_S, 49L),
      identical(prototype_config()$manuscript_commit,
                "254281e680fd6ee9fa08ff159a92abbe6124d289"))
cat("Design loader/reference interface checks passed:", checks, "checks\n")
