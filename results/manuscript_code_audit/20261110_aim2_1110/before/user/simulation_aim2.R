# Aim 2 user entry: configure -> prepare -> run. Loading only defines functions.
# Uses the unchanged installed-package controller; no package rebuild is needed.
#
# cfg <- aim2_config(output_dir = "~/tsahec_runs/aim2_example01",
#   calibration_seed = YOUR_NEW_INTEGER_SEED,
#   M_range = 140:200, eta_grid = .93, theta_U_grid = .45,
#   R_calibration = 5L, R_validation = 0L, B = 100L, B_boot = 100L)
# plan_dir <- prepare_aim2_user(cfg, mode = "local_preview")
# result <- run_aim2_user(plan_dir)
# Preview results are test-only; formal mode retains frozen-input/readiness checks.

.aim2_user_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (name in c("ofile", "file")) {
      path <- frame[[name]]
      if (is.character(path) && length(path) == 1L && !is.na(path) &&
          basename(path) == "simulation_aim2.R" && file.exists(path)) {
        entry <- normalizePath(path, mustWork = TRUE); break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) stop("Source user/simulation_aim2.R from the maintained source tree.")
  root <- dirname(dirname(entry))
  if (!file.exists(file.path(root, "R/simulation/aim2_user_runtime.R"))) {
    stop("Aim 2 source tree is incomplete.")
  }
  root
})
sys.source(file.path(.aim2_user_root, "R/simulation/aim2_user_runtime.R"),
           envir = environment())
