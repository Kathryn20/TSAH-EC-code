# Purpose: load D1-D6 rules without a DGP or replicate/calibration controller.
# Input: source this file from the repository root.
# Output: design functions and the existing minimal infrastructure. Historical
# prototype_config() remains a debug compatibility object, not the current
# manuscript specification; see design_reference_parameters().
for (file in c("planning_helpers.R", "target_size_planning.R",
               "prototype_core.R", "design_reference.R", "design_stage1.R",
               "design_target_size.R", "prototype_source.R",
               "design_recruitment.R", "prototype_ec.R", "prototype_analysis.R")) {
  source(file.path("R", file), local = FALSE)
}
