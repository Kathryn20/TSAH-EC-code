# Aim 1 user entry: fixed-input comparisons after Validation, or historical debug runs.
# Sourcing this file only defines functions. No patients, RNG or runs are created.
# Use the maintained source tree on either a local computer or a server; no package rebuild.
#
# cfg <- aim1_config(output_dir = "~/tsahec_runs/aim1_example01",
#   master_seed = YOUR_NEW_INTEGER_SEED,
#   manuscript_commit = "YOUR_CURRENT_40_CHARACTER_MANUSCRIPT_COMMIT",
#   x = 41L, M = 140L, n_H = 280L, R = 1L,
#   scenario_ids = "H1", lambda = .50, B = 100L, B_boot = 100L,
#   prior_rng_schedule_files = c("/absolute/path/to/prior/rng_schedule.csv"))
# plan_dir <- prepare_aim1_user(cfg)  # freezes inputs; no patient generation
# result <- run_aim1_user(plan_dir)  # explicit execution
# result <- run_aim1_user(plan_dir, resume = TRUE) # verifies/skips completed tasks
# For the manuscript comparison, use aim1_validated_config(validation_dir, output_dir,
#   master_seed) and the same prepare/run calls. The passing rule supplies M(42).

.aim1_user_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (name in c("ofile", "file")) {
      path <- frame[[name]]
      if (is.character(path) && length(path) == 1L && !is.na(path) &&
          basename(path) == "simulation_aim1.R" && file.exists(path)) {
        entry <- normalizePath(path, mustWork = TRUE); break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) stop("Source user/simulation_aim1.R from the maintained source tree.")
  root <- dirname(dirname(entry))
  if (!file.exists(file.path(root, "R/load_aim1.R"))) stop("Aim 1 checkout is incomplete.")
  root
})
sys.source(file.path(.aim1_user_root, "R/simulation/aim1_user_runtime.R"),
           envir = environment())
sys.source(file.path(.aim1_user_root, "R/simulation/aim1_sensitivity.R"), envir = environment())
sys.source(file.path(.aim1_user_root, "R/reporting/aim1_tables.R"), envir = environment())
