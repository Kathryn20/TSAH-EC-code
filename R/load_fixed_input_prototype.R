# Source from the repository root, using the native R installation.
for (file in c("prototype_core.R", "prototype_data.R", "prototype_source.R",
               "design_recruitment.R", "prototype_ec.R", "prototype_analysis.R",
               "prototype_run.R")) {
  source(file.path("R", file), local = FALSE)
}
