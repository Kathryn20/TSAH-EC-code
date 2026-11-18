# One configuration for Tables 3--7. No patients, RNG or preparation on source().
# M=155 is an expected lookup, not authority to bypass independent Validation.
aim1_rcc_output_dir <- function() {
  path.expand(Sys.getenv("TSAHEC_AIM1_OUTPUT",
    "~/tsahec_runs/aim1_n70_x42_M155_R2000_01"))
}

aim1_rcc_inputs <- function() {
  seed <- Sys.getenv("TSAHEC_AIM1_SEED")
  if (!grepl("^[1-9][0-9]*$", seed) || !is.finite(as.numeric(seed)) ||
      as.numeric(seed) > .Machine$integer.max) {
    stop("Set TSAHEC_AIM1_SEED to a prespecified unused positive integer.")
  }
  prior_list <- Sys.getenv("TSAHEC_AIM1_PRIOR_LIST")
  prior <- character()
  if (nzchar(prior_list)) {
    prior_list <- path.expand(prior_list)
    if (!file.exists(prior_list)) stop("The prior RNG path-list file is missing.")
    prior <- trimws(readLines(prior_list, warn = FALSE))
    prior <- prior[nzchar(prior)]
  }
  aim1_rcc_config(
    validation_review_dir = Sys.getenv("TSAHEC_AIM1_VALIDATION_REVIEW",
      "/gpfs/home/yk20y/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK"),
    output_dir = aim1_rcc_output_dir(),
    master_seed = as.integer(seed),
    prior_rng_schedule_files = prior,
    n_S = 70L, x = 42L, n_H = 300L, M = 155L,
    R = 2000L, batch_size = 200L, B = 1000L, B_boot = 1000L
  )
}
