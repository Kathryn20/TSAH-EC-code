# One newly generated H1 packet, four methods, fixed x41/M140/B100/Bboot100.
# From repository root: /opt/homebrew/bin/Rscript --vanilla examples/aim1_single_replicate.R [NEW_OUTPUT_ROOT]
# This is a repository entry; it does not reinstall or modify the installed package.
run_aim1_single_debug <- function(output_dir = NULL) {
  if (dir.exists("results/package_smoke/20261103_local01/library")) {
    .libPaths(c(normalizePath("results/package_smoke/20261103_local01/library"), .libPaths()))
  }
  source("R/load_aim1.R", local = FALSE)
  if (is.null(output_dir)) {
    parent <- "results/aim1_interface_debug"
    dir.create(parent, recursive = TRUE, showWarnings = FALSE)
    output_dir <- tempfile("H1_x41_M140_", tmpdir = parent)
  }
  if (file.exists(output_dir) || dir.exists(output_dir)) stop("Choose an entirely new debug output root.")
  prior <- list.files("results", pattern = "^(rng_schedule|rng_streams)\\.csv$",
                      recursive = TRUE, full.names = TRUE)
  spec <- list(plan_name = "aim1_x41_M140_H1_debug", n_S = 68L, x = 41L, M = 140L,
    n_H = 230L, scenario_ids = "H1",
    settings = list(stable_moderate = list(lambda = .50, baseline_profile = "stable")),
    methods = c("support", "matching", "planning_only", "rct_only"),
    R = 1L, B = 100L, B_boot = 100L, master_seed = 2026110581L,
    manuscript_commit = "f7494c47be9e8f1caee6365d8affeedfb35d93d6",
    output_dir = output_dir, M_source = "supplied_debug",
    kappa = .50, rho_min = .10, xi = .50, alpha_star = .05,
    p0 = .45, p1 = .60, prior_rng_schedule_files = prior)
  plan <- prepare_aim1_plan(spec)
  if (!dir.create(plan$spec$output_dir, recursive = TRUE)) stop("Cannot create debug root.")
  saveRDS(plan, file.path(plan$spec$output_dir, "aim1_plan.rds"))
  jsonlite::write_json(plan$spec, file.path(plan$spec$output_dir, "specification.json"),
                       pretty = TRUE, auto_unbox = TRUE, digits = 16)
  cat("Output root:", plan$spec$output_dir, "\n")
  result <- run_aim1_replicate(plan, "stable_moderate", "H1", 1L)
  print(result$method_records[, c("method", "planning_ess", "n_cc_plan", "n_e_final",
    "n_cc_final", "n_locked_ec", "ess_op", "ess_lock", "final_ec_ess",
    "ate", "se", "ci_lower", "ci_upper", "phi2", "analysis_status")], row.names = FALSE)
  cat("PASS: one shared H1 packet / four method executions; formal simulation=0.\n")
  cat("Audit directory:", result$audit_path, "\n")
  invisible(result)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) stop("Supply at most one new output root.")
  run_aim1_single_debug(if (length(args)) args[[1L]] else NULL)
}
