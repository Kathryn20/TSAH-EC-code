# Design rules and analysis only. No DGP, synthetic review or trial controller.
# Historical function names remain; current reference settings are explicit.
source("R/source_manifest.R", local = FALSE)
.tsah_load_sources(c("runtime_support.R", "design_config.R", "planning_helpers.R",
  "target_size_planning.R", "design_reference.R", "design_stage1.R",
  "design_target_size.R", "source_ps.R", "design_recruitment.R",
  "ec_information.R", "matching_selector.R", "matching_planning.R", "final_analysis.R"))
