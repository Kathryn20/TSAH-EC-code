# D1-D6 rules only: no DGP, debug, pilot, or outer controller.
# Historical prototype_config() remains a compatibility object, not the current specification.
source("R/source_manifest.R", local = FALSE)
.tsah_load_sources(c("planning_helpers.R", "target_size_planning.R", "prototype_core.R", "design_reference.R", "design_stage1.R", "design_target_size.R", "prototype_source.R", "design_recruitment.R", "prototype_ec.R", "matching_selector.R", "prototype_analysis.R"))
